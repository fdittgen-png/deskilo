// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — feature route list: the decisions and alerts (in the calendar hub, the inbox or a page of their own) and validation settings.
// A route is one GoRoute and its RouteAccess here; router.dart only composes
// the lists.
import 'dart:async';

import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/calendar/providers/calendar_view_request.dart';
import '../../features/events/presentation/screens/validation_settings_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/screens/inbox_screen.dart';
import '../open_rights.dart';
import '../route_access.dart';
import '../route_env.dart';

/// The page of the decisions and alerts, a page of the shell. It stands in the calendar where the calendar holds the
/// alerts, and beside the messages otherwise; whoever decides and opens neither of them reads it here.
RouteBase decisionsRoute(RouteEnv env) => GoRoute(
  path: Routes.events,
  redirect: (context, state) {
    if (!env.featureEnabled(WorkspaceFeature.eventsTab)) return '/messages';
    final inCalendar =
        env.featureEnabled(WorkspaceFeature.calendarTab) && env.featureEnabled(WorkspaceFeature.calendarHub);
    final to = inCalendar ? Routes.calendar : '/messages';
    // Until every right is read the usual page is asked for; it waits for the rights itself.
    final here = env.ref.read(openRightsProvider).whole && !mayOpen(to, env.permissions);
    // Off the routing frame: setting a provider mid-redirect is
    // modifying state while the tree is building.
    unawaited(
      Future.microtask(
        () => inCalendar && !here
            ? env.ref.read(calendarAlertsRequestProvider.notifier).request()
            : env.ref.read(inboxTabControllerProvider.notifier).show(InboxTab.alerts),
      ),
    );
    if (here) return null;
    // #3065 — the address names the view, so reload and Back return to
    // the alerts, not to the calendar's first view.
    return inCalendar ? '/calendar?view=alerts' : '/messages';
  },
  builder: (context, state) => const InboxScreen(),
);

/// Routes of the events feature that stand over the shell.
List<RouteBase> eventsRoutes(RouteEnv env) {
  return [
    GoRoute(
      path: '/validation',
      // #816 — the `manageValidation` permission, which the server's
      // write policy now asks too (0144); owners always hold it.
      redirect: env.guard(
        const RouteAccess(permission: WorkspacePermission.manageValidation),
      ),
      builder: (context, state) => const ValidationSettingsScreen(),
    ),
  ];
}
