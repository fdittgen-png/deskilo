// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of the settings values: of the business, for who may change its settings, and of the whole installation, for
// its operator (the page says so to anybody else, as the server refuses them).
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../core/settings/settings.dart';
import '../../features/directory/presentation/account_portal_entry.dart';
import '../../features/mcp/presentation/business_move_screen.dart';
import '../../features/mcp/presentation/business_moved_screen.dart';
import '../../features/mcp/presentation/member_before_screen.dart';
import '../../features/mcp/presentation/old_records_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/screens/settings_values_screen.dart';
import '../../features/workspace/presentation/screens/system_date_screen.dart';
import '../route_access.dart';
import '../route_env.dart';

/// The two addresses of the settings values, both only while single values may be changed, and the move of the business to another
/// server: for its owner before it, and for each member after it.
List<GoRoute> settingsValuesRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.businessMove,
    redirect: env.guard(
      const RouteAccess(
        features: [WorkspaceFeature.businessesOnOtherServers],
        bypass: RoleBypass.owner,
        to: Routes.settings,
      ),
    ),
    builder: (context, state) => const BusinessMoveScreen(),
  ),
  // a date in force must stay changeable when the function is switched off later: the page itself says that no new one can be chosen
  GoRoute(
    path: Routes.systemDate,
    redirect: env.guard(const RouteAccess(bypass: RoleBypass.owner, to: Routes.settings)),
    builder: (context, state) => const SystemDateScreen(),
  ),
  // the operator of the installation helps a business whose day is stuck; nobody else is shown a date there, and the server refuses them
  GoRoute(
    path: '${Routes.systemDate}/:${SystemDateScreen.businessParam}',
    builder: (context, state) => SystemDateScreen(business: state.pathParameters[SystemDateScreen.businessParam]),
  ),
  // no function closes it: the server let the business go, so its page shows whatever is switched on
  GoRoute(path: Routes.businessMoved, builder: (context, state) => const BusinessMovedScreen(actions: [AccountPortalEntry()])),
  // open to whoever is signed in: once the old records are gone nobody belongs to the business here
  GoRoute(
    path: '${Routes.businessMoved}/:business',
    builder: (context, state) => BusinessMovedScreen(
      elsewhere: (server: state.uri.queryParameters['server'] ?? '', business: state.pathParameters['business']!),
      actions: const [AccountPortalEntry()],
    ),
  ),
  GoRoute(
    path: Routes.oldRecords,
    redirect: env.guard(
      const RouteAccess(
        features: [WorkspaceFeature.businessesOnOtherServers],
        bypass: RoleBypass.owner,
        to: Routes.settings,
      ),
    ),
    builder: (context, state) => const OldRecordsScreen(),
  ),
  // open to whoever is signed in: they are a member of nothing here yet
  GoRoute(path: Routes.memberBefore, builder: (context, state) => const MemberBeforeScreen()),
  GoRoute(
    path: Routes.settingsValues,
    redirect: env.guard(
      const RouteAccess(
        features: [WorkspaceFeature.configurableSettings],
        permission: WorkspacePermission.workspaceSettings,
        to: '/settings',
      ),
    ),
    builder: (context, state) => const SettingsValuesScreen(),
  ),
  GoRoute(
    path: Routes.installationSettings,
    redirect: env.guard(
      const RouteAccess(features: [WorkspaceFeature.configurableSettings], to: '/profiles'),
    ),
    builder: (context, state) => const SettingsValuesScreen(scope: SettingScope.platform),
  ),
];
