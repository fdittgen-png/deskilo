// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4532 -- the accounting export profiles' route list (Master data): the numbers an accountant's file needs, kept per issuer. One GoRoute and
// its RouteAccess; router.dart composes the list.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/money/presentation/screens/accounting_export_profiles_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Routes of the accountingExportProfiles feature.
List<RouteBase> accountingExportProfileRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.moneyAccountingExportProfiles,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.accountingExportProfiles], to: '/money')),
    builder: (context, state) => const AccountingExportProfilesScreen(),
  ),
];
