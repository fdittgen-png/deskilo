// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question a list of sales documents (the orders, the quotes) asks the server, and the page it answers: the rows, how many
// documents each chip holds, how many the question finds and what they come to. An older server answers every document whole:
// [salesListPageOf] makes the same page of those, and the Demo answers by it too.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/text/collation.dart';

/// How many rows a list asks for at a time, and the most one page may hold.
const int salesListPageSize = 50;
const int salesListPageMost = 200;

/// What a list asks for, in the words of the server. A part left out asks for every document.
@immutable
class SalesListQuery {
  const SalesListQuery({
    this.status,
    this.type,
    this.standing,
    this.projectId,
    this.customerIds,
    this.text = '',
    this.sort,
    this.descending = false,
  });

  final String? status;

  /// The kind of an order, and how its goods stand; the quotes know neither.
  final String? type;
  final String? standing;
  final String? projectId;

  /// The customers whose documents alone are asked for; none of them finds nothing.
  final List<String>? customerIds;
  final String text;

  /// The column the rows are sorted by; null: newest first.
  final String? sort;
  final bool descending;

  /// This question of [customers] alone, among those it names already, in place of its text.
  SalesListQuery ofCustomers(Set<String> customers) => SalesListQuery(
    status: status,
    type: type,
    standing: standing,
    projectId: projectId,
    customerIds: [...customerIds?.where(customers.contains) ?? customers],
    sort: sort,
    descending: descending,
  );

  /// Whether it leaves documents out.
  bool get narrows =>
      status != null || type != null || standing != null || projectId != null || customerIds != null || text.trim().isNotEmpty;

  /// The question as the server reads it.
  Map<String, Object?> toWire() => {
    'status': ?status,
    'type': ?type,
    'standing': ?standing,
    'project_id': ?projectId,
    'customer_ids': ?customerIds,
    if (text.trim().isNotEmpty) 'text': text.trim(),
    if (sort != null) ...{'sort': sort, 'descending': descending},
  };

  @override
  bool operator ==(Object other) => other is SalesListQuery && jsonEncode(toWire()) == jsonEncode(other.toWire());

  @override
  int get hashCode => jsonEncode(toWire()).hashCode;
}

/// One page of a list, and what the server counts over every document the question finds.
@immutable
class SalesListPage<R> {
  const SalesListPage({
    required this.rows,
    required this.counts,
    required this.matched,
    required this.totals,
    required this.withoutTotal,
    this.next,
  });

  /// Reads an answer whose rows stand under [key]. An answer of another shape is a failure, never an empty list.
  factory SalesListPage.fromJson(Object? raw, {required String key, required R Function(JsonReader row) row}) {
    final r = JsonReader.of(raw, context: 'a page of the $key');
    final counts = JsonReader.of(r.raw('counts'), context: 'the counts of the $key');
    final totals = [for (final t in r.requiredList('totals')) JsonReader.of(t, context: 'the totals of the $key')];
    return SalesListPage(
      rows: [for (final each in r.requiredList(key)) row(JsonReader.of(each, context: 'a row of the $key'))],
      counts: {for (final id in counts.json.keys) id: counts.integer(id)},
      matched: r.integer('matched'),
      totals: {for (final t in totals) t.string('currency'): t.integer('total_cents')},
      withoutTotal: r.integer('without_total'),
      next: r.objectOrNull('next')?.json,
    );
  }

  /// This page with [row] in place of each of its rows.
  SalesListPage<S> shownAs<S>(S Function(R row) row) => SalesListPage(
    rows: [for (final each in rows) row(each)],
    counts: counts,
    matched: matched,
    totals: totals,
    withoutTotal: withoutTotal,
    next: next,
  );

  final List<R> rows;

  /// How many documents each chip holds, by its id.
  final Map<String, int> counts;
  final int matched;

  /// What the documents found come to, each currency for itself.
  final Map<String, int> totals;

  /// How many of them have no amount yet: they are in no total.
  final int withoutTotal;

  /// Where the next page goes on, to be sent back unchanged; null after the last row.
  final Map<String, Object?>? next;
}

/// What the app knows and the documents of an older server do not say: the names of the customers by subject, and the
/// currency of the business, without which a draft says no net amount.
typedef SalesListKnown = ({Map<String, String> names, String? currency});

/// Nothing known beside the documents.
const SalesListKnown nothingKnown = (names: {}, currency: null);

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

/// Whether each word [typed] is in [text], in whatever order; capitals and accents do not count.
bool saysEachWord(String text, String typed) {
  final said = foldForSearch(text);
  return foldForSearch(typed.trim()).split(RegExp(r'\s+')).every(said.contains);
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
