// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The papers and the goods of the business among what search finds: its quotes, its customers' orders, its orders to
// suppliers, the items of its stock and its projects, each by its number or name and by the customer or the supplier it
// is for. Each kind is offered where its function is on and to whoever its page opens for, and names people as the list
// page of that kind does: under an invented name while the app is filmed.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../core/l10n/context_l10n.dart';
import '../core/navigation/routes.dart';
import '../core/text/search_match.dart';
import '../core/trace/trace_logger.dart';
import '../features/money/domain/billing_customer.dart';
import '../features/money/presentation/orders/order_text.dart' show orderTypeLabel;
import '../features/money/presentation/quotes/quote_text.dart' show quoteCustomerNames;
import '../features/money/providers/billing_customer_providers.dart';
import '../features/money/providers/customer_order_providers.dart';
import '../features/money/providers/customer_quote_providers.dart';
import '../features/money/providers/purchase_order_providers.dart';
import '../features/projects/presentation/project_contacts.dart' show projectCustomerNames;
import '../features/projects/providers/project_providers.dart';
import '../features/search/domain/search_result.dart';
import '../features/stock/providers/stock_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';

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
      source('quote', () async {
        final names = _customerNames(ref, workspaceId, quoteCustomerNames);
        final quotes = await _answer(ref, customerQuotesProvider(workspaceId).future);
        final customers = await names;
        return quotes.map(
          (q) => (
            id: q.id,
            name: q.reference,
            kind: l10n.reportDocQuote,
            who: customers[q.subjectId] ?? '',
            route: Routes.moneyQuote(Uri.encodeComponent(q.id)),
          ),
        );
      }),
    if (on(WorkspaceFeature.salesOrders) && sales)
      source('order', () async {
        final names = _customerNames(ref, workspaceId, quoteCustomerNames);
        final list = await _answer(ref, businessOrdersProvider(workspaceId).future);
        final customers = await names;
        return list.orders.map(
          (o) => (
            id: o.id,
            name: o.reference,
            kind: orderTypeLabel(l10n, o.type),
            who: customers[o.subjectId] ?? '',
            route: Routes.moneyOrder(Uri.encodeComponent(o.id)),
          ),
        );
      }),
    if (on(WorkspaceFeature.purchases) &&
        on(WorkspaceFeature.purchaseOrders) &&
        may(const {WorkspacePermission.viewFinances, WorkspacePermission.managePurchases}))
      source('purchase-order', () async {
        final orders = await _answer(ref, purchaseOrdersProvider(workspaceId).future);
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
        final items = await _answer(ref, stockItemsProvider(workspaceId).future);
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
        final book = await _answer(ref, projectBookProvider(workspaceId).future);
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

/// The answer of the read [future]. It is listened to until it is there: a page under the search window that shows the
/// same list sleeps, and a list that only sleeping pages listen to is not read to its end.
Future<T> _answer<T>(WidgetRef ref, ProviderListenable<Future<T>> future) async {
  final reading = ref.listenManual(future, (_, _) {});
  try {
    return await reading.read();
  } finally {
    reading.close();
  }
}

/// The customers' names by subject, as [named] takes them from the list. Customers that cannot be read leave the papers
/// without a name, as their list pages do: a quote is still found by its number.
Future<Map<String, String>> _customerNames(
  WidgetRef ref,
  String workspaceId,
  Map<String, String> Function(List<BillingParty>) named,
) => _answer(ref, billingCustomersProvider(workspaceId).future).then(
  named,
  onError: (Object e, StackTrace st) {
    TraceLogger.instance.warn('search', 'the customers behind the papers were not read', error: e, stackTrace: st);
    return const <String, String>{};
  },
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
      if (searchMatches(query, [r.name, r.who]))
        SearchResult(
          id: '$id:${r.id}',
          kind: SearchKind.record,
          source: id,
          title: r.name ?? r.who,
          where: r.name == null || r.who.isEmpty ? r.kind : _where(r.kind, r.who),
          route: r.route,
        ),
  ];
}
