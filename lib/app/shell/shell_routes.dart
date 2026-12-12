// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — the shell route: its builder and the five destination branches.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/members/presentation/screens/directory_screen.dart';
import '../../features/money/presentation/screens/money_screen.dart';
import '../../features/reservations/presentation/screens/reserve_screen.dart';
import '../../features/sessions/presentation/session_booking_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/screens/inbox_screen.dart';
import '../../features/workspace/presentation/screens/workspace_overview_screen.dart';
import '../desk_calendar/desk_calendar_branch.dart';
import '../projects/projects.dart';
import '../route_access.dart';
import '../route_env.dart';
import 'shell_destinations.dart';
import 'shell_screen.dart';

/// The shell around the five destinations.
StatefulShellRoute shellRoute(RouteEnv env) => StatefulShellRoute.indexedStack(
  builder: (context, state, navigationShell) =>
      ShellScreen(navigationShell: navigationShell),
  branches: [
    // #687 — the first destination is the MESSAGING CENTRE. The
    // plan moved to Réserver, which since #685 carries the editor
    // and the way back to now, so the tab was drawing the same
    // canvas twice and the slot is better spent.
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/messages',
          // The calendar hub holds the alerts and events: this path
          // (a fallback target all over the router) opens it.
          redirect: (context, state) =>
              env.featureEnabled(WorkspaceFeature.calendarTab) &&
                  env.featureEnabled(WorkspaceFeature.calendarHub) &&
                  env.featureEnabled(WorkspaceFeature.eventsTab)
              ? '/calendar'
              : null,
          // The workspace's alerts and requests, plus one door to the
          // messenger in Me (#2210: the old conversation list is gone).
          builder: (context, state) => const InboxScreen(),
        ),
        // #2583 / #3060 — the overview: what needs the person, then the
        // figures. Inside the shell so the drawer or the sidebar is there
        // from every entry (a deep link included).
        GoRoute(
          path: '/workspace-overview',
          redirect: env.guard(
            const RouteAccess(
              features: [WorkspaceFeature.workspaceOverview],
            ),
          ),
          builder: (context, state) => const WorkspaceOverviewScreen(),
        ),
        // #3632 — the classes to book: whoever may book books for themselves; the server decides every rule. In the
        // shell, beside the overview, so Classes is a destination of the bar and the menu.
        GoRoute(
          path: Routes.sessionBooking,
          redirect: env.guard(
            const RouteAccess(permission: WorkspacePermission.makeReservations, features: [WorkspaceFeature.sessions]),
          ),
          builder: (context, state) => SessionBookingScreen(key: ValueKey(state.uri.query), query: state.uri.queryParameters),
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/calendar',
          redirect: env.guard(
            const RouteAccess(features: [WorkspaceFeature.calendarTab]),
          ),
          // #718 — the hub when the feature is on, the classic
          // reservations calendar when it is off; picked per build.
          builder: (context, state) =>
              Column(children: [
            ActivityStrip(day: DateTime.tryParse(state.uri.queryParameters['day'] ?? '')),
            Expanded(child: DeskCalendarBranch(query: state.uri.queryParameters)),
          ]),
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          // Member directory (#224, tab since #230; briefly an
          // inbox face in #702, a tab again in #707) — gated by
          // the membersDirectory feature.
          path: '/directory',
          redirect: env.guard(
            const RouteAccess(features: [WorkspaceFeature.membersDirectory]),
          ),
          builder: (context, state) => const DirectoryScreen(),
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: '/money',
          redirect: env.guard(
            const RouteAccess(features: [WorkspaceFeature.moneyTab]),
          ),
          builder: (context, state) => const MoneyScreen(),
        ),
      ],
    ),
    StatefulShellBranch(
      routes: [
        GoRoute(
          // The Reserve hub behind the raised centre button. A
          // shell branch (not a pushed route) so the bottom bar
          // stays visible and functional on the hub. #3550 — a business
          // without places has no hub: it lands on the messages.
          path: '/reserve',
          // #3551 — every "home" entry goes through here: a business without
          // places opens where its landing rule says, not on a fallback.
          redirect: (context, state) =>
              env.mounted && !env.featureEnabled(WorkspaceFeature.placeBooking)
              ? landingRouteFor(env.enabledFeatures)
              : env.guard(
                  const RouteAccess(features: [WorkspaceFeature.placeBooking]),
                )(context, state),
          builder: (context, state) => ReserveScreen(
            key: ValueKey(state.uri.query),
            resource: state.uri.queryParameters['resource'],
            initialDay: DateTime.tryParse(state.uri.queryParameters['day'] ?? ''),
            activity: (day) => ActivityStrip(reserve: true, day: day, resource: state.uri.queryParameters['resource']),
          ),
        ),
      ],
    ),
  ],
);
