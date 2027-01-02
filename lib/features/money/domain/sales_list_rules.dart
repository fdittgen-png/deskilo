// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a page of a sales list is made of whole documents: for the Demo, and for an older server that answers every document whole. It
// finds, counts, adds up and sorts as the server does.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/text/collation.dart';
import 'sales_list.dart';

/// How the page function reads a document [W] of one of the two lists.
@immutable
class SalesListRules<W> {
  const SalesListRules({
    required this.id,
    required this.subject,
    required this.reference,
    required this.total,
    required this.counted,
    required this.keeps,
    required this.sorts,
  });

  final String Function(W document) id;
  final String Function(W document) subject;
  final String? Function(W document) reference;

  /// What the document comes to; null while nobody knows.
  final ({String currency, int minor})? Function(W document) total;

  /// Which documents each chip holds, by its id.
  final Map<String, bool Function(W document)> counted;

  /// Whether a document is of the kind and the project asked for.
  final bool Function(W document, SalesListQuery query) keeps;

  /// What a document is sorted by, for each column beside the number and the customer; null where it has no such value.
  final Map<String, num? Function(W document)> sorts;
}

/// The page of [query] after the row that [after] names, made of [all] the documents of the business, newest first. It finds,
/// counts, adds up and sorts as the server does.
SalesListPage<W> salesListPageOf<W>(
  List<W> all,
  SalesListQuery query, {
  required SalesListRules<W> rules,
  required Map<String, String> names,
  Map<String, Object?>? after,
  int limit = salesListPageSize,
}) {
  final kept = _kept(all, query, rules, names);
  bool chosen(String? chip, W d) => chip == null || (rules.counted[chip] ?? (throw ArgumentError.value(chip, 'chip')))(d);
  final found = [for (final d in kept) if (chosen(query.status, d) && chosen(query.standing, d)) d];
  final (totals, without) = _addedUp(found, rules);
  final key = _keyOf(query.sort, rules, names);
  final sorted = key == null ? found : _sorted(found, key, descending: query.descending);
  final from = after == null ? 0 : _placeAfter(after, sorted, rules);
  final to = (from + limit.clamp(1, salesListPageMost)).clamp(0, sorted.length);
  return SalesListPage(
    rows: sorted.sublist(from, to),
    counts: {for (final MapEntry(key: id, value: holds) in rules.counted.entries) id: kept.where(holds).length},
    matched: found.length,
    totals: totals,
    withoutTotal: without,
    next: to < sorted.length ? {'id': rules.id(sorted[to - 1]), 'place': to} : null,
  );
}

/// The documents that the chips count: of the kind, the project and the customers asked for, with the typed text in their number or
/// their customer's name.
List<W> _kept<W>(List<W> all, SalesListQuery query, SalesListRules<W> rules, Map<String, String> names) {
  final text = query.text.trim();
  final buyers = query.customerIds?.toSet();
  bool says(W d) => saysEachWord('${rules.reference(d) ?? ''} ${names[rules.subject(d)] ?? ''}', text);
  return [
    for (final d in all)
      if (rules.keeps(d, query) && (buyers == null || buyers.contains(rules.subject(d))) && (text.isEmpty || says(d))) d,
  ];
}

/// What [found] come to, each currency for itself, and how many of them have no amount yet.
(Map<String, int>, int) _addedUp<W>(List<W> found, SalesListRules<W> rules) {
  final totals = <String, int>{};
  var without = 0;
  for (final d in found) {
    final total = rules.total(d);
    if (total == null) {
      without++;
    } else {
      totals.update(total.currency, (sum) => sum + total.minor, ifAbsent: () => total.minor);
    }
  }
  return (totals, without);
}

/// What the documents are sorted by in the column [sort]; null without one.
Comparable<Object?>? Function(W document)? _keyOf<W>(String? sort, SalesListRules<W> rules, Map<String, String> names) {
  switch (sort) {
    case null:
      return null;
    case 'number':
      return (d) => switch (rules.reference(d)) {
        null || '' => null,
        final number => DocumentNumber(number),
      };
    case 'customer':
      return (d) => switch (names[rules.subject(d)]) {
        null || '' => null,
        final name => FoldedName(name),
      };
    default:
      return rules.sorts[sort] ?? (throw ArgumentError.value(sort, 'sort'));
  }
}

/// Where the page after [after] begins in [sorted]. The row it names may be gone: then as many rows are passed as were shown.
int _placeAfter<W>(Map<String, Object?> after, List<W> sorted, SalesListRules<W> rules) {
  final last = JsonReader.of(after, context: 'the place of a page');
  final id = last.stringOrNull('id');
  final at = sorted.indexWhere((d) => rules.id(d) == id);
  return at < 0 ? (last.intOrNull('place') ?? 0).clamp(0, sorted.length) : at + 1;
}

/// [found] by [key]: a document without the value comes last whichever way it is sorted, and equal ones stay newest first.
List<W> _sorted<W>(List<W> found, Comparable<Object?>? Function(W document) key, {required bool descending}) {
  final keys = [for (final d in found) key(d)];
  final order = [for (var i = 0; i < found.length; i++) i]
    ..sort((a, b) {
      final (left, right) = (keys[a], keys[b]);
      final way = switch ((left, right)) {
        (null, null) => 0,
        (null, _) => 1,
        (_, null) => -1,
        (final l?, final r?) => descending ? r.compareTo(l) : l.compareTo(r),
      };
      return way != 0 ? way : a.compareTo(b);
    });
  return [for (final i in order) found[i]];
}
