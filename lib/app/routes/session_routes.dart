// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the sessions' route list (Master data): the rooms and the practitioners of a business that gives
// sessions. Each GoRoute asks the sessions and the right to manage the services; router.dart composes the list.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/sessions/presentation/session_practitioners_screen.dart';
import '../../features/sessions/presentation/session_products_screen.dart';
import '../../features/sessions/presentation/session_rooms_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Routes of the sessions feature.
List<RouteBase> sessionRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.sessionRooms,
    redirect: env.guard(
      const RouteAccess(permission: WorkspacePermission.manageServices, features: [WorkspaceFeature.sessions]),
    ),
    builder: (context, state) => const SessionRoomsScreen(),
  ),
  GoRoute(
    path: Routes.sessionPractitioners,
    redirect: env.guard(
      const RouteAccess(permission: WorkspacePermission.manageServices, features: [WorkspaceFeature.sessions]),
    ),
    builder: (context, state) => const SessionPractitionersScreen(),
  ),
  // #3633 -- the passes and memberships the business sells
  GoRoute(
    path: Routes.sessionProducts,
    redirect: env.guard(
      const RouteAccess(
        permission: WorkspacePermission.manageServices,
        features: [WorkspaceFeature.sessions, WorkspaceFeature.sessionPasses],
      ),
    ),
    builder: (context, state) => const SessionProductsScreen(),
  ),
];
