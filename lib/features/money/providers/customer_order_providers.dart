// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the seller's sales orders.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

import '../../../core/trace/trace_logger.dart';
import '../application/customer_order_commands.dart';
import '../application/quote_deposit_commands.dart';
import '../data/supabase_customer_order_repository.dart';
import '../data/supabase_quote_deposits.dart';
import '../domain/customer_order.dart';
import '../domain/customer_quote.dart' show QuoteDepositPort;
import '../domain/order_project_choice.dart';
import 'credit_providers.dart';
import 'money_workspace_seam.dart';
import 'recorded_suppliers.dart' show recordingOrderSupply;
import 'supplier_providers.dart' show shownWithSuppliers;

export 'goods_abroad_providers.dart' show goodsAbroadRepositoryProvider, goodsProofsRepositoryProvider;
export 'order_payments_left_out_providers.dart' show orderPaymentsLeftOutReaderProvider;

final customerOrderRepositoryProvider = Provider<CustomerOrderRepository>(
  (ref) => SupabaseCustomerOrderRepository(ref.watch(moneyClientProvider)),
);

/// What the issuer does to an order.
final customerOrderCommandProvider = Provider<CustomerOrderCommands>(
  (ref) => CustomerOrderCommands(ref.watch(customerOrderRepositoryProvider)),
);

/// The deposits asked of confirmed orders.
final orderDepositPortProvider = Provider<QuoteDepositPort>(
  (ref) => SupabaseQuoteDeposits.ofOrder(ref.watch(moneyClientProvider)),
);

/// What the issuer does about a deposit asked of an order.
final orderDepositCommandProvider = Provider<QuoteDepositCommands>(
  (ref) => QuoteDepositCommands.ofOrder(ref.watch(orderDepositPortProvider), ref.watch(customerOrderCommandProvider)),
);

/// The kind of order the order list shows, chosen above it; null shows every
/// kind. It is forgotten when the list closes, so the list opens on every kind.
final orderListTypeProvider = NotifierProvider.autoDispose<OrderListType, OrderType?>(OrderListType.new);

/// The kind the order list is filtered by; the server does the filtering.
class OrderListType extends Notifier<OrderType?> {
  @override
  OrderType? build() => null;

  /// Shows the orders of [type] only; null shows every kind.
  void choose(OrderType? type) => state = type;
}

/// The orders of one workspace, of the kind the list is filtered by. A refusal
/// (no right, switched off, an older host) stays an error the screen words; it
/// is never read as "no orders". No silent retry: the screen offers its own.
final customerOrdersProvider = FutureProvider.autoDispose.family<CustomerOrderList, String>(
  (ref, workspaceId) =>
      ref.watch(customerOrderRepositoryProvider).orders(workspaceId, type: ref.watch(orderListTypeProvider)),
  retry: (_, _) => null,
  name: 'customerOrdersProvider',
);

/// What the order list shows: the orders, or what is left to deliver of them.
enum OrderListView { orders, remaining }

/// The view of the order list; forgotten when the list closes, so it opens on the orders.
final orderListViewProvider = NotifierProvider.autoDispose<_OrderListViewChoice, OrderListView>(_OrderListViewChoice.new);

/// The view the person chose above the order list.
class _OrderListViewChoice extends Notifier<OrderListView> {
  @override
  OrderListView build() => OrderListView.orders;

  /// Shows [view].
  void choose(OrderListView view) => state = view;
}

/// Every line of the orders of one workspace with something left to deliver. A refusal stays an error the view words.
final orderBacklogProvider = FutureProvider.autoDispose.family<List<OrderBacklogLine>, String>(
  (ref, workspaceId) => ref.watch(customerOrderRepositoryProvider).backlog(workspaceId),
  retry: (_, _) => null,
  name: 'orderBacklogProvider',
);

/// Every order of one workspace, whatever the list shows: the orders the editor
/// offers a return order to name.
final businessOrdersProvider = FutureProvider.autoDispose.family<CustomerOrderList, String>(
  (ref, workspaceId) => ref.watch(customerOrderRepositoryProvider).orders(workspaceId),
  retry: (_, _) => null,
  name: 'businessOrdersProvider',
);

/// The projects an order may name, of one workspace. The composition root wires it from the
/// project book (money never imports the projects); with nothing wired there is none to choose.
final orderProjectChoicesProvider = FutureProvider.autoDispose.family<List<OrderProjectChoice>, String>(
  (ref, workspaceId) async => const [],
  retry: (_, _) => null,
  name: 'orderProjectChoicesProvider',
);

/// Whether the person may read the project book, as the server asks: the book is on, and they may issue invoices.
final mayReadOrderProjectsProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.standaloneInvoicing) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices),
);

/// The schema number of the server the workspace is on; null while it is not known. The composition root wires it.
final orderServerSchemaProvider = Provider<int?>((ref) => null);

/// Reads the projects of one workspace again after a failure. The composition root wires it to the project book.
final orderProjectsReadAgainProvider = Provider<void Function(String workspaceId)>(
  (ref) => (workspaceId) => ref.invalidate(orderProjectChoicesProvider(workspaceId)),
);

/// One order with its revisions, as the server answers it now.
final customerOrderProvider = FutureProvider.autoDispose
    .family<CustomerOrder, ({String workspaceId, String orderId})>(
      (ref, key) => ref.watch(customerOrderRepositoryProvider).orderById(key.workspaceId, key.orderId),
      retry: (_, _) => null,
      name: 'customerOrderProvider',
    );

/// What closing the rest of one order makes of its total, at the revision in force. It is read again with the order, so a delivery
/// recorded elsewhere changes it. A refusal stays an error the form words.
final orderRestPreviewProvider = FutureProvider.autoDispose
    .family<OrderRestPreview, ({String workspaceId, String orderId})>(
      (ref, key) async {
        final orders = ref.watch(customerOrderRepositoryProvider);
        final order = await ref.watch(customerOrderProvider(key).future);
        final inForce = order.current;
        if (inForce == null) throw const OrderRefusal(OrderRefusalKind.state);
        return orders.previewRest(key.workspaceId, key.orderId, revision: inForce.revision);
      },
      retry: (_, _) => null,
      name: 'orderRestPreviewProvider',
    );

/// Whether the person may ask what an order needs: the business keeps stock, and they see it, manage it or buy.
final mayReadOrderSupplyProvider = Provider.autoDispose<bool>((ref) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement)) return false;
  const either = {WorkspacePermission.viewStock, WorkspacePermission.manageStock, WorkspacePermission.managePurchases};
  return ref.watch(myPermissionsProvider).any(either.contains);
});

/// What one order still needs and who can bring it, its suppliers invented while the app is filmed. Null when there is
/// nothing to say, and nothing is asked for whoever may not know it. A failure is traced here and stays an error.
final orderSupplyProvider = FutureProvider.autoDispose
    .family<OrderSupply?, ({String workspaceId, String orderId})>(
      (ref, key) async {
        if (!ref.watch(mayReadOrderSupplyProvider)) return null;
        try {
          return await shownWithSuppliers(
            ref,
            key.workspaceId,
            ref.watch(customerOrderRepositoryProvider).supply(key.workspaceId, key.orderId),
            (supply, keys) => supply == null ? null : recordingOrderSupply(supply, keys),
          );
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'what an order still needs was not read', error: e, stackTrace: st);
          rethrow;
        }
      },
      retry: (_, _) => null,
      name: 'orderSupplyProvider',
    );

/// Who moved one order and when, newest first, a page at a time. A refusal of the first page stays an error the card
/// words; it is never read as an order nothing happened to.
final customerOrderHistoryProvider = AsyncNotifierProvider.autoDispose
    .family<_OrderHistoryWalk, OrderHistoryShown, ({String workspaceId, String orderId})>(
      _OrderHistoryWalk.new,
      retry: (_, _) => null,
      name: 'customerOrderHistoryProvider',
    );

/// The part of an order's history that was read so far.
@immutable
class OrderHistoryShown {
  const OrderHistoryShown({required this.events, this.next, this.loading = false, this.error});

  /// The events of every page read, newest first.
  final List<OrderEvent> events;

  /// The cursor of the next page; null when the whole history is shown.
  final Map<String, Object?>? next;

  /// The next page is being read.
  final bool loading;

  /// Why the next page could not be read; [events] stay, and the same page can be asked again.
  final Object? error;
}

/// Reads one order's history: its newest page, then an earlier one each time [showEarlier] is asked.
class _OrderHistoryWalk extends AsyncNotifier<OrderHistoryShown> {
  _OrderHistoryWalk(this.key);

  /// The order, and the business that holds it.
  final ({String workspaceId, String orderId}) key;

  /// Read again, it goes back as far as the person had asked, so that they keep their place.
  @override
  Future<OrderHistoryShown> build() async {
    final orders = ref.watch(customerOrderRepositoryProvider);
    final shown = state.value?.events.length ?? 0;
    var page = await orders.history(key.workspaceId, key.orderId);
    final events = [...page.events];
    while (events.length < shown && page.next != null) {
      page = await orders.history(key.workspaceId, key.orderId, before: page.next);
      events.addAll(page.events);
    }
    return OrderHistoryShown(events: events, next: page.next);
  }

  /// Reads the page before the events shown and adds it below them. Asked again after a failure it asks the same page;
  /// while a page is read, or when nothing is earlier, it does nothing.
  Future<void> showEarlier() async {
    final shown = state.value;
    final before = shown?.next;
    if (shown == null || before == null || shown.loading) return;
    final reading = OrderHistoryShown(events: shown.events, next: before, loading: true);
    state = AsyncData(reading);
    OrderHistoryShown read;
    try {
      final page = await ref
          .read(customerOrderRepositoryProvider)
          .history(key.workspaceId, key.orderId, before: before);
      read = OrderHistoryShown(events: [...shown.events, ...page.events], next: page.next);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'an earlier page of an order history was not read', error: e, stackTrace: st);
      read = OrderHistoryShown(events: shown.events, next: before, error: e);
    }
    // the history was read afresh, or closed, meanwhile: this page belongs to the one that is gone
    if (!ref.mounted || !identical(state.value, reading)) return;
    state = AsyncData(read);
  }
}
