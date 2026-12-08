// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the sales orders' routes: the list, one order and its editor
// (`new` for a new order). One feature (salesOrders) guards all three; the
// server still decides who may act.
import 'package:go_router/go_router.dart';

import '../../features/money/presentation/screens/customer_order_editor_screen.dart';
import '../../features/money/presentation/screens/customer_order_screen.dart';
import '../../features/money/presentation/screens/customer_orders_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../route_access.dart';
import '../route_env.dart';

/// The path parameter naming the order.
const _orderIdParam = 'id';

/// Routes of the salesOrders feature.
List<RouteBase> customerOrderRoutes(RouteEnv env) {
  final guard = env.guard(const RouteAccess(features: [WorkspaceFeature.salesOrders], to: '/money'));
  return [
    GoRoute(path: '/money/orders', redirect: guard, builder: (context, state) => const CustomerOrdersScreen()),
    GoRoute(
      path: '/money/orders/:id',
      redirect: guard,
      builder: (context, state) => CustomerOrderScreen(orderId: state.pathParameters[_orderIdParam]!),
    ),
    GoRoute(
      path: '/money/orders/:id/edit',
      redirect: guard,
      builder: (context, state) => CustomerOrderEditorScreen(orderId: state.pathParameters[_orderIdParam]!),
    ),
  ];
}
