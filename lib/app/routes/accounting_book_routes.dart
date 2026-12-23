// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3616, #4645 -- the pages of the books: the files handed to the accountant, and the chart of accounts.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/money/presentation/accounting_export_refusals.dart' show BookStep;
import '../../features/money/presentation/books/chart_of_accounts_screen.dart';
import '../../features/money/presentation/screens/accounting_exports_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../route_access.dart';
import '../route_env.dart';
import '../space_rental/rate_card_access.dart';
import '../space_rental/space_rental_screen.dart';

/// The routes of the books' own pages, and the places' rental prices.
List<RouteBase> accountingBookRoutes(RouteEnv env) => [
  // #4690 — the rental prices of the business's offices and levels.
  GoRoute(
    path: Routes.spaceRental,
    redirect: env.guard(
      RouteAccess(
        features: const [WorkspaceFeature.placeBooking, WorkspaceFeature.spaceRental, WorkspaceFeature.billingCustomers],
        permission: WorkspacePermission.manageBilling,
        // the rooms practitioners hire are priced on the same page, and what the business rents itself is kept there
        or: RouteAccess(
          when: (access) =>
              pricesHiredRooms(access.featureEnabled, access.permissions) ||
              seesRentedFromOthers(access.featureEnabled, access.permissions),
        ),
        to: '/money',
      ),
    ),
    builder: (context, state) => SpaceRentalScreen(part: rentalPartOf(state.uri)),
  ),
  // The books: who keeps them, the accounts, the files.
  GoRoute(
    path: Routes.bookChart,
    redirect: env.guard(
      const RouteAccess(
        features: [WorkspaceFeature.moneyTab, WorkspaceFeature.accountingBook],
        to: '/money',
      ),
    ),
    builder: (context, state) =>
        ChartOfAccountsScreen(
          siteId: state.uri.queryParameters[ChartOfAccountsScreen.siteQuery],
          step: BookStep.values.asNameMap()[state.uri.queryParameters[ChartOfAccountsScreen.stepQuery]],
        ),
  ),
  // #3616 — the files handed to the accountant, as records.
  GoRoute(
    path: '/money/accounting/exports',
    redirect: env.guard(
      const RouteAccess(
        features: [WorkspaceFeature.moneyTab, WorkspaceFeature.accountingPeriods],
        to: '/money',
      ),
    ),
    builder: (context, state) => const AccountingExportsScreen(),
  ),
];
