// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the sessions' route list: the rooms and the practitioners of a business that gives sessions
// (Master data), asking the right to manage the services, and the classes to book (#3632), asking the right to book.
// Each asks the sessions; router.dart composes the list.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/sessions/presentation/session_booking_screen.dart';
import '../../features/sessions/presentation/session_holdings_screen.dart';
import '../../features/sessions/presentation/session_practitioners_screen.dart';
import '../../features/sessions/presentation/session_products_screen.dart';
import '../../features/sessions/presentation/session_rooms_screen.dart';
import '../../features/sessions/presentation/session_timetable_screen.dart';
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
  GoRoute(
    path: Routes.sessionTimetable,
    redirect: env.guard(
      const RouteAccess(permission: WorkspacePermission.manageServices, features: [WorkspaceFeature.sessions]),
    ),
    builder: (context, state) => const SessionTimetableScreen(),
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
  // #3632 — whoever may book books for themselves; the server decides every rule
  GoRoute(
    path: Routes.sessionBooking,
    redirect: env.guard(
      const RouteAccess(permission: WorkspacePermission.makeReservations, features: [WorkspaceFeature.sessions]),
    ),
    builder: (context, state) => const SessionBookingScreen(),
  ),
  // #3633 -- what a person holds: every member reads their own
  GoRoute(
    path: Routes.sessionHoldings,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.sessions, WorkspaceFeature.sessionPasses])),
    builder: (context, state) => const SessionHoldingsScreen(),
  ),
];
