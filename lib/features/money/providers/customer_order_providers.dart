// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the seller's sales orders.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/customer_order_commands.dart';
import '../data/supabase_customer_order_repository.dart';
import '../domain/customer_order.dart';
import 'credit_providers.dart';

final customerOrderRepositoryProvider = Provider<CustomerOrderRepository>(
  (ref) => SupabaseCustomerOrderRepository(ref.watch(moneyClientProvider)),
);

/// What the issuer does to an order.
final customerOrderCommandProvider = Provider<CustomerOrderCommands>(
  (ref) => CustomerOrderCommands(ref.watch(customerOrderRepositoryProvider)),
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
);

/// What the order list shows: the orders, or what is left to deliver of them.
enum OrderListView { orders, remaining }

/// The view of the order list; forgotten when the list closes, so it opens on the orders.
final orderListViewProvider = NotifierProvider.autoDispose<OrderListViewChoice, OrderListView>(OrderListViewChoice.new);

/// The view the person chose above the order list.
class OrderListViewChoice extends Notifier<OrderListView> {
  @override
  OrderListView build() => OrderListView.orders;

  /// Shows [view].
  void choose(OrderListView view) => state = view;
}

/// Every line of the orders of one workspace with something left to deliver. A refusal stays an error the view words.
final orderBacklogProvider = FutureProvider.autoDispose.family<List<OrderBacklogLine>, String>(
  (ref, workspaceId) => ref.watch(customerOrderRepositoryProvider).backlog(workspaceId),
  retry: (_, _) => null,
);

/// Every order of one workspace, whatever the list shows: the orders the editor
/// offers a return order to name.
final businessOrdersProvider = FutureProvider.autoDispose.family<CustomerOrderList, String>(
  (ref, workspaceId) => ref.watch(customerOrderRepositoryProvider).orders(workspaceId),
  retry: (_, _) => null,
);

/// The projects a project order may name, as (id, title), of one workspace. The composition root wires it from the
/// project book (money never imports the projects); with nothing wired there is none to choose.
final orderProjectChoicesProvider = FutureProvider.autoDispose.family<List<({String id, String title})>, String>(
  (ref, workspaceId) async => const [],
);

/// One order with its revisions, as the server answers it now.
final customerOrderProvider = FutureProvider.autoDispose
    .family<CustomerOrder, ({String workspaceId, String orderId})>(
      (ref, key) => ref.watch(customerOrderRepositoryProvider).orderById(key.workspaceId, key.orderId),
      retry: (_, _) => null,
    );

/// Who moved one order and when, oldest first. A refusal stays an error the
/// card words; it is never read as an order nothing happened to.
final customerOrderHistoryProvider = FutureProvider.autoDispose
    .family<List<OrderEvent>, ({String workspaceId, String orderId})>(
      (ref, key) => ref.watch(customerOrderRepositoryProvider).history(key.workspaceId, key.orderId),
      retry: (_, _) => null,
    );
