// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question a list of sales documents (the orders, the quotes) asks the server, and the page it answers: the rows, how many
// documents each chip holds, how many the question finds and what they come to. An older server answers every document whole:
// `sales_list_rules.dart` makes the same page of those, and the Demo answers by it too.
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

/// Whether each word [typed] is in [text], in whatever order; capitals and accents do not count.
bool saysEachWord(String text, String typed) {
  final said = foldForSearch(text);
  return foldForSearch(typed.trim()).split(RegExp(r'\s+')).every(said.contains);
}
