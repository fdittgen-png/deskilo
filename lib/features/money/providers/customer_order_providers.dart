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

/// The orders of one workspace. A refusal (no right, switched off, an older
/// host) stays an error the screen words; it is never read as "no orders".
/// No silent retry: the screen offers its own.
final customerOrdersProvider = FutureProvider.autoDispose.family<CustomerOrderList, String>(
  (ref, workspaceId) => ref.watch(customerOrderRepositoryProvider).orders(workspaceId),
  retry: (_, _) => null,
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
