// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lists of the orders and of the quotes as a page shows them: what the person asks for, the rows read so far, and the next part.
// An answer to a question that is no longer asked is dropped; a change on the server reads as many rows again as were shown.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:meta/meta.dart';

import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/kit/records_table_model.dart' show RecordsQuery;
import '../domain/billing_customer.dart';
import '../domain/customer_order.dart';
import '../domain/customer_quote.dart' show CustomerQuoteRow;
import 'billing_customer_providers.dart';
import 'credit_providers.dart' show spaceCurrencyProvider;
import 'customer_order_providers.dart';
import 'customer_quote_providers.dart';
import 'money_workspace_seam.dart';

/// A list on a page: the business, and the customer whose documents alone it was opened with.
typedef SalesListKey = ({String workspaceId, String? customer});

/// What the person asks a list for: in its table, and of which customer.
typedef _SalesListAsked = ({RecordsQuery table, String? customer});

/// Holds what is asked of a list while its page is open.
class _SalesListAsking extends Notifier<_SalesListAsked> {
  _SalesListAsking(this._key);

  final SalesListKey _key;

  @override
  _SalesListAsked build() => (table: const RecordsQuery(), customer: _key.customer);

  /// The chip, the text and the order of the table.
  void table(RecordsQuery query) => state = (table: query, customer: state.customer);

  /// Shows the documents of every customer again.
  void everyCustomer() => state = (table: state.table, customer: null);
}

/// What is asked of the order list, and of the quote list.
final orderListAskingProvider = NotifierProvider.autoDispose.family<_SalesListAsking, _SalesListAsked, SalesListKey>(
  _SalesListAsking.new,
);
final quoteListAskingProvider = NotifierProvider.autoDispose.family<_SalesListAsking, _SalesListAsked, SalesListKey>(
  _SalesListAsking.new,
);

/// The rows of a list read so far, with what the server counts over all the question finds.
@immutable
class SalesListShown<R> {
  const SalesListShown({required this.query, required this.rows, required this.page, this.reading = false, this.failed = false});

  /// The question these rows answer.
  final SalesListQuery query;
  final List<R> rows;

  /// The page read last: its counts, its totals, and where the next one goes on.
  final SalesListPage<R> page;

  /// Whether the next part is being read, and whether it could not be.
  final bool reading;
  final bool failed;
}

/// Reads a list a part at a time.
abstract class _SalesListWalk<R> extends AsyncNotifier<SalesListShown<R>> {
  /// Counts the questions: an answer to one before is nobody's.
  int _round = 0;

  /// The question as the server is asked it; what it is made of is watched here.
  SalesListQuery question();

  /// The id of the document [row] shows.
  String idOf(R row);

  /// [rows] with those of the next [part]. A document that changed meanwhile can stand in both: it stays where it was seen.
  List<R> _with(List<R> rows, List<R> part) {
    final seen = {for (final row in rows) idOf(row)};
    return [...rows, for (final row in part) if (seen.add(idOf(row))) row];
  }

  /// Reads one page from the repository.
  Future<SalesListPage<R>> read(SalesListQuery query, {Map<String, Object?>? after, required int limit, required bool fresh});

  @override
  Future<SalesListShown<R>> build() async {
    _round++;
    final before = state.value;
    final query = question();
    final again = before == null || before.query == query;
    // a change somewhere else keeps the person's place: as many rows as they had
    final wanted = again ? before?.rows.length ?? 0 : 0;
    int part(int have) => (wanted - have).clamp(salesListPageSize, salesListPageMost);
    var page = await read(query, limit: part(0), fresh: again);
    var rows = page.rows;
    while (rows.length < wanted && page.next != null) {
      page = await read(query, after: page.next, limit: part(rows.length), fresh: again);
      rows = _with(rows, page.rows);
    }
    return SalesListShown(query: query, rows: rows, page: page);
  }

  /// Reads the next part under the rows shown. One that fails leaves them, and says so.
  Future<void> showMore() async {
    final shown = state.value;
    final next = shown?.page.next;
    if (shown == null || next == null || shown.reading || state.isLoading) return;
    final round = _round;
    state = AsyncData(SalesListShown(query: shown.query, rows: shown.rows, page: shown.page, reading: true));
    SalesListShown<R> answer;
    try {
      final page = await read(shown.query, after: next, limit: salesListPageSize, fresh: false);
      answer = SalesListShown(query: shown.query, rows: _with(shown.rows, page.rows), page: page);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the next part of a list was not read', error: e, stackTrace: st);
      answer = SalesListShown(query: shown.query, rows: shown.rows, page: shown.page, failed: true);
    }
    if (ref.mounted && round == _round) state = AsyncData(answer);
  }

  /// [asked] as a question: its chip is a state, or how goods stand where [standings] names it.
  SalesListQuery questionOf(
    _SalesListAsked asked, {
    required ProviderListenable<AsyncValue<List<BillingParty>>> customers,
    String? type,
    Set<String> standings = const {},
  }) {
    final (:table, :customer) = asked;
    final standing = standings.contains(table.chip);
    final query = SalesListQuery(
      status: standing ? null : table.chip,
      standing: standing ? table.chip : null,
      type: type,
      // the records joined into the customer's own are theirs too
      customerIds: customer == null
          ? null
          : ref
                .watch(joinedRecordsProvider.select((j) => ([...?j.value?.recordsOf(customer), customer]..sort()).join(' ')))
                .split(' ')
                .toSet()
                .toList(),
      text: table.text,
      sort: table.sortColumn,
      descending: !table.ascending,
    );
    if (table.text.trim().isEmpty || !ref.watch(recordingPrivacyProvider)) return query;
    return recordedQuestion(query, _names(ref.watch(customers)));
  }

  /// What the documents of an older server do not say, as far as it is read.
  SalesListKnown known(ProviderListenable<AsyncValue<List<BillingParty>>> customers) =>
      (names: _names(ref.read(customers)), currency: ref.read(spaceCurrencyProvider));
}

/// The names of [customers] by subject, as far as they are read.
Map<String, String> _names(AsyncValue<List<BillingParty>> customers) => {
  for (final c in customers.value ?? const <BillingParty>[]) c.subjectId: c.displayName, // empty-ok: a name not read is no name
};

/// [query] while invented names are shown: a text that fits some of the [invented] asks for those customers, whom the server
/// knows by other names.
SalesListQuery recordedQuestion(SalesListQuery query, Map<String, String> invented) {
  final meant = {
    for (final MapEntry(key: id, value: name) in invented.entries)
      if (saysEachWord(name, query.text)) id,
  };
  return meant.isEmpty ? query : query.ofCustomers(meant);
}

/// The list of the orders.
final customerOrderPagesProvider = AsyncNotifierProvider.autoDispose
    .family<_OrderWalk, SalesListShown<CustomerOrderRow>, SalesListKey>(
      _OrderWalk.new,
      retry: (_, _) => null,
      name: 'customerOrderPagesProvider',
    );

/// The chips of the order list that say how the goods stand.
const _orderStandings = {'to-deliver', 'part-delivered', 'late'};

class _OrderWalk extends _SalesListWalk<CustomerOrderRow> {
  _OrderWalk(this._key);

  final SalesListKey _key;

  @override
  String idOf(CustomerOrderRow row) => row.id;

  @override
  SalesListQuery question() => questionOf(
    ref.watch(orderListAskingProvider(_key)),
    customers: billingCustomersWithOneTimeProvider(_key.workspaceId),
    type: ref.watch(orderListTypeProvider)?.wire,
    standings: _orderStandings,
  );

  @override
  Future<SalesListPage<CustomerOrderRow>> read(
    SalesListQuery query, {
    Map<String, Object?>? after,
    required int limit,
    required bool fresh,
  }) => ref
      .read(customerOrderRepositoryProvider)
      .ordersPage(
        _key.workspaceId,
        query,
        after: after,
        limit: limit,
        fresh: fresh,
        known: known(billingCustomersWithOneTimeProvider(_key.workspaceId)),
      );
}

/// The list of the quotes.
final customerQuotePagesProvider = AsyncNotifierProvider.autoDispose
    .family<_QuoteWalk, SalesListShown<CustomerQuoteRow>, SalesListKey>(
      _QuoteWalk.new,
      retry: (_, _) => null,
      name: 'customerQuotePagesProvider',
    );

class _QuoteWalk extends _SalesListWalk<CustomerQuoteRow> {
  _QuoteWalk(this._key);

  final SalesListKey _key;

  @override
  String idOf(CustomerQuoteRow row) => row.id;

  @override
  SalesListQuery question() => questionOf(
    ref.watch(quoteListAskingProvider(_key)),
    customers: billingCustomersProvider(_key.workspaceId),
  );

  @override
  Future<SalesListPage<CustomerQuoteRow>> read(
    SalesListQuery query, {
    Map<String, Object?>? after,
    required int limit,
    required bool fresh,
  }) => ref
      .read(customerQuoteRepositoryProvider)
      .quotesPage(
        _key.workspaceId,
        query,
        after: after,
        limit: limit,
        fresh: fresh,
        known: known(billingCustomersProvider(_key.workspaceId)),
      );
}

/// Every order that [query] finds, page after page to the last one.
Future<List<CustomerOrderRow>> everyOrder(CustomerOrderRepository orders, String workspaceId, SalesListQuery query) async {
  var page = await orders.ordersPage(workspaceId, query, limit: salesListPageMost);
  // by id: an order that changed meanwhile can stand in two parts
  final rows = {for (final row in page.rows) row.id: row};
  while (page.next != null) {
    page = await orders.ordersPage(workspaceId, query, after: page.next, limit: salesListPageMost);
    for (final row in page.rows) {
      rows.putIfAbsent(row.id, () => row);
    }
  }
  return [...rows.values];
}

/// The orders of one customer, for the choice of the one a return gives back.
final ordersOfCustomerProvider = FutureProvider.autoDispose
    .family<List<CustomerOrderRow>, ({String workspaceId, String subjectId})>(
      (ref, key) => everyOrder(
        ref.watch(customerOrderRepositoryProvider),
        key.workspaceId,
        SalesListQuery(customerIds: [key.subjectId]),
      ),
      retry: (_, _) => null,
      name: 'ordersOfCustomerProvider',
    );

/// How many orders of a customer are open: drafts, and confirmed ones that are not invoiced.
final openOrdersOfCustomerProvider = FutureProvider.autoDispose.family<int, ({String workspaceId, String subjectId})>(
  (ref, key) async {
    final page = await ref
        .watch(customerOrderRepositoryProvider)
        .ordersPage(key.workspaceId, SalesListQuery(customerIds: [key.subjectId]), limit: 1);
    return (page.counts[OrderStatus.draft.name] ?? 0) + (page.counts[OrderStatus.confirmed.name] ?? 0);
  },
  retry: (_, _) => null,
  name: 'openOrdersOfCustomerProvider',
);
