// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The papers and the goods of the business among what search finds: its quotes, its customers' orders, its orders to
// suppliers, the items of its stock and its projects, each by its number or name and by the customer or the supplier it
// is for. Each kind is offered where its function is on and to whoever its page opens for, and names people as the list
// page of that kind does: under an invented name while the app is filmed.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/context_l10n.dart';
import '../core/navigation/routes.dart';
import '../core/privacy/recording_providers.dart';
import '../core/text/search_match.dart';
import '../features/money/domain/billing_customer.dart';
import '../features/money/domain/customer_order.dart';
import '../features/money/domain/customer_quote.dart' show CustomerQuoteRow;
import '../features/money/presentation/orders/order_text.dart' show orderTypeLabel;
import '../features/money/presentation/quotes/quote_text.dart' show quoteCustomerNames;
import '../features/money/providers/billing_customer_providers.dart';
import '../features/money/providers/customer_order_providers.dart';
import '../features/money/providers/customer_quote_providers.dart';
import '../features/money/providers/purchase_order_providers.dart';
import '../features/money/providers/sales_list_providers.dart' show recordedQuestion;
import '../features/projects/presentation/project_contacts.dart' show projectCustomerNames;
import '../features/projects/providers/project_providers.dart';
import '../features/search/domain/search_result.dart';
import '../features/stock/providers/stock_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'search_reads.dart';

/// Where an order to a supplier opens, before its id.
const _purchaseOrders = '/money/purchase-orders/order';

/// One record as its list page names it: its number or name (null: it has none yet), what it is, whom it is for ('' when
/// it names nobody), and its address.
typedef _Record = ({String id, String? name, String kind, String who, String route});

/// The sources of the quotes, orders, purchase orders, items and projects this person may read.
List<SearchSource> recordSearchSources(BuildContext context, WidgetRef ref) {
  final workspaceId = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
  if (workspaceId == null) return const [];
  final l10n = context.l10n;
  final features = ref.watch(enabledFeaturesSyncProvider);
  final rights = ref.watch(myPermissionsProvider);
  bool on(WorkspaceFeature f) => features.contains(f);
  bool may(Set<WorkspacePermission> any) => rights.any(any.contains);
  // who issues invoices or reads the finances opens the quotes and the orders
  final sales = may(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances});
  _RecordSource source(String id, Future<Iterable<_Record>> Function() read) =>
      _RecordSource(id, read, l10n.searchRecordWhere);
  return [
    if (on(WorkspaceFeature.customerQuotes) && sales)
      _salesSource<CustomerQuoteRow>(
        ref,
        'quote',
        workspaceId,
        where: l10n.searchRecordWhere,
        page: ref.read(customerQuoteRepositoryProvider).quotesPage,
        record: (r) => (
          id: r.id,
          name: r.reference,
          kind: l10n.reportDocQuote,
          subject: r.subjectId,
          customer: r.customerName,
          route: Routes.moneyQuote(Uri.encodeComponent(r.id)),
        ),
      ),
    if (on(WorkspaceFeature.salesOrders) && sales)
      _salesSource<CustomerOrderRow>(
        ref,
        'order',
        workspaceId,
        where: l10n.searchRecordWhere,
        page: ref.read(customerOrderRepositoryProvider).ordersPage,
        record: (r) => (
          id: r.id,
          name: r.reference,
          kind: orderTypeLabel(l10n, r.type),
          subject: r.subjectId,
          customer: r.customerName,
          route: Routes.moneyOrder(Uri.encodeComponent(r.id)),
        ),
      ),
    if (on(WorkspaceFeature.purchases) &&
        on(WorkspaceFeature.purchaseOrders) &&
        may(const {WorkspacePermission.viewFinances, WorkspacePermission.managePurchases}))
      source('purchase-order', () async {
        final orders = await searchRead(ref, purchaseOrdersProvider(workspaceId).future);
        return orders.map(
          (o) => (
            id: o.id,
            name: o.shownNumber,
            kind: l10n.reportDocPurchaseOrder,
            who: o.supplierName,
            route: '$_purchaseOrders/${Uri.encodeComponent(o.id)}',
          ),
        );
      }),
    if (on(WorkspaceFeature.stockManagement) &&
        may(const {WorkspacePermission.viewStock, WorkspacePermission.manageStock}))
      source('item', () async {
        final items = await searchRead(ref, stockItemsProvider(workspaceId).future);
        // the search keeps the first few: an item switched off stays findable, after those in use
        return [...items.where((i) => i.active), ...items.where((i) => !i.active)].map(
          (i) => (
            id: i.id,
            name: i.name,
            kind: l10n.acctMapKindItem,
            who: '',
            route: '${Routes.stockItems}/${Uri.encodeComponent(i.id)}',
          ),
        );
      }),
    if (on(WorkspaceFeature.standaloneInvoicing) && may(const {WorkspacePermission.issueInvoices}))
      source('project', () async {
        final names = _customerNames(ref, workspaceId, projectCustomerNames);
        final book = await searchRead(ref, projectListProvider(workspaceId).future);
        final customers = await names;
        return book.projects.map(
          (p) => (
            id: p.id,
            name: p.title,
            kind: l10n.projectsKindProject,
            who: customers[p.customer] ?? '',
            route: Routes.moneyProject(Uri.encodeComponent(p.id)),
          ),
        );
      }),
  ];
}

/// The customers' names by subject, as [named] takes them from the list. Customers that cannot be read leave the papers
/// without a name, as their list pages do: a quote is still found by its number.
Future<Map<String, String>> _customerNames(
  WidgetRef ref,
  String workspaceId,
  Map<String, String> Function(List<BillingParty>) named,
) async => named(
  await searchReadOr(
    ref,
    billingCustomersProvider(workspaceId).future,
    without: const <BillingParty>[],
    trace: 'the customers behind the papers were not read',
  ),
);

/// How many documents of a list search takes: the server puts the newest first.
const _salesFound = 20;

/// Reads the page of a sales list that a question asks for, as its repository does.
typedef _SalesPage<R> =
    Future<SalesListPage<R>> Function(String workspaceId, SalesListQuery query, {int limit, SalesListKnown known});

/// The documents of a sales list: its server is asked with the typed text, and the few it finds are named as the list names them.
SearchSource _salesSource<R>(
  WidgetRef ref,
  String id,
  String workspaceId, {
  required String Function(String kind, String who) where,
  required _SalesPage<R> page,
  required ({String id, String? name, String kind, String subject, String customer, String route}) Function(R row) record,
}) {
  final recorded = ref.read(recordingPrivacyProvider);
  return _AskedSource(id, (text) async {
    final names = await _customerNames(ref, workspaceId, quoteCustomerNames);
    final query = SalesListQuery(text: text);
    final found = await page(
      workspaceId,
      recorded ? recordedQuestion(query, names) : query,
      limit: _salesFound,
      known: (names: names, currency: null),
    );
    return [
      for (final r in found.rows.map(record))
        // the server knows the true names too: a document found by one is not shown under its invented name
        if (!recorded || searchMatches(text, [r.name, names[r.subject]]))
          (id: r.id, name: r.name, kind: r.kind, who: names[r.subject] ?? (recorded ? '' : r.customer), route: r.route),
    ];
  }, where);
}

/// A kind of record whose server finds what fits the typed text.
class _AskedSource implements SearchSource {
  const _AskedSource(this.id, this._ask, this._where);

  @override
  final String id;

  final Future<List<_Record>> Function(String text) _ask;
  final String Function(String kind, String who) _where;

  @override
  Future<List<SearchResult>> search(String query) async =>
      query.trim().isEmpty ? const [] : [for (final r in await _ask(query)) _result(id, r, _where)];
}

/// What search shows of [r], a record of the source [id].
SearchResult _result(String id, _Record r, String Function(String kind, String who) where) => SearchResult(
  id: '$id:${r.id}',
  kind: SearchKind.record,
  source: id,
  title: r.name ?? r.who,
  where: r.name == null || r.who.isEmpty ? r.kind : where(r.kind, r.who),
  route: r.route,
);

/// One kind of record, found by its number or name and by whom it is for.
class _RecordSource implements SearchSource {
  const _RecordSource(this.id, this._read, this._where);

  @override
  final String id;

  /// Every record of this kind, as its list page names them.
  final Future<Iterable<_Record>> Function() _read;

  /// What a record is and whom it is for, in one line.
  final String Function(String kind, String who) _where;

  /// A record without a number is a draft: it goes by the customer or the supplier it is for.
  @override
  Future<List<SearchResult>> search(String query) async => [
    for (final r in await _read())
      if (searchMatches(query, [r.name, r.who])) _result(id, r, _where),
  ];
}
