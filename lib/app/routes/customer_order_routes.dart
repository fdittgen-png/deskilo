// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the sales orders' routes: the list, one order and its editor
// (`new` for a new order). One feature (salesOrders) guards all three; the
// server still decides who may act.
import 'package:go_router/go_router.dart';

import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../features/money/presentation/screens/charge_codes_screen.dart';
import '../../features/money/presentation/screens/customer_order_editor_screen.dart';
import '../../features/money/presentation/screens/customer_order_screen.dart';
import '../../features/money/presentation/screens/customer_orders_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../route_access.dart';
import '../route_env.dart';

/// The path parameter naming the order.
const _orderIdParam = 'id';

/// Routes of the salesOrders feature, with the kinds of delivery charge its orders can carry.
List<RouteBase> customerOrderRoutes(RouteEnv env) {
  final guard = env.guard(const RouteAccess(features: [WorkspaceFeature.salesOrders], to: '/money'));
  return [
    GoRoute(
      path: '/money/orders',
      onExit: leaveRecord,
      redirect: guard,
      builder: (context, state) => CustomerOrdersScreen(customerId: state.uri.queryParameters[customerQuery]),
      // #4795 -- an order is a child of its list: beside it on a large window, a page of its own over it below that
      routes: [
        GoRoute(
          path: ':$_orderIdParam',
          onExit: leaveRecord,
          redirect: guard,
          pageBuilder: (context, state) => recordPage(context, state, (id) => CustomerOrderScreen(orderId: id)),
        ),
      ],
    ),
    GoRoute(
      path: '/money/orders/:id/edit',
      redirect: guard,
      builder: (context, state) => CustomerOrderEditorScreen(
        orderId: state.pathParameters[_orderIdParam]!,
        showMissing: Routes.showsMissing(state.uri),
        customerId: state.uri.queryParameters[customerQuery],
      ),
    ),
    GoRoute(
      path: Routes.moneyChargeCodes,
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.salesOrders, WorkspaceFeature.deliveryCharges], to: '/money'),
      ),
      builder: (context, state) => const ChargeCodesScreen(),
    ),
  ];
}
