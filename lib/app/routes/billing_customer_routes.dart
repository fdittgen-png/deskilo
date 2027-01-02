// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 -- the billing customers' route list: whom the business invoices, with
// or without an account, and the groups it sorts them into. Each GoRoute has its
// RouteAccess; router.dart composes the list.
import 'package:go_router/go_router.dart';

import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../features/money/presentation/screens/billing_customers_screen.dart';
import '../../features/money/presentation/screens/customer_groups_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Routes of the billingCustomers feature.
List<RouteBase> billingCustomerRoutes(RouteEnv env) => [
  GoRoute(
    path: '/money/customers',
    onExit: leaveRecord,
    redirect: env.guard(
      const RouteAccess(
        features: [WorkspaceFeature.billingCustomers],
        to: '/money',
      ),
    ),
    builder: (context, state) => const BillingCustomersScreen(),
  ),
  GoRoute(
    path: Routes.moneyCustomerGroups,
    onExit: leaveRecord,
    redirect: env.guard(
      const RouteAccess(
        features: [WorkspaceFeature.billingCustomers],
        to: '/money',
      ),
    ),
    builder: (context, state) => const CustomerGroupsScreen(),
  ),
];
