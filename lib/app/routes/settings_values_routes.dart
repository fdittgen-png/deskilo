// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of the settings values: of the business, for who may change its settings, and of the whole installation, for
// its operator (the page says so to anybody else, as the server refuses them).
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../core/settings/settings.dart';
import '../../features/mcp/presentation/business_move_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/screens/settings_values_screen.dart';
import '../route_access.dart';
import '../route_env.dart';

/// The two addresses of the settings values, both only while single values may be changed, and the move of the business to another
/// server, for its owner alone.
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
