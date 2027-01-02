// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async' show scheduleMicrotask;

import 'package:deskilo_task_guide_ui/window_observer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderListenableSelect;
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/backend/app_floor.dart';
import '../core/backend/schema_version.dart';
import '../core/demo/demo_reload_marker.dart';
import '../core/demo/demo_reload_marker_provider.dart';
import '../core/navigation/routes.dart' show kHomeAddress;
import '../core/observe/task_observer.dart' show taskObserver;
import '../core/realtime/old_reads.dart';
import '../core/trace/trace_place.dart';
import '../core/ui/unsaved_changes_guard.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/kiosk/providers/kiosk_mode.dart';
import '../features/mcp/providers/business_moved_providers.dart';
import '../features/profile/providers/profile_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_schema_providers.dart';
import 'entry_intents.dart';
import 'entry_resumption.dart';
import 'format_surface_sync.dart';
import 'not_found/not_found_page.dart';
import 'open_rights.dart';
import 'opening_route.dart';
import 'page_routes.dart';
import 'page_waits.dart';
import 'resume_places.dart';
import 'route_classes.dart' show kDefaultHome;
import 'route_env.dart';
import 'route_ownership.dart' show currentPatternOf;
import 'route_redirect.dart';
import 'routes/accounting_export_profile_routes.dart';
import 'routes/auth_routes.dart';
import 'routes/billing_customer_routes.dart';
import 'routes/customer_order_routes.dart';
import 'routes/customer_quote_routes.dart';
import 'routes/directory_routes.dart';
import 'routes/editor_routes.dart';
import 'routes/events_routes.dart';
import 'routes/help_routes.dart';
import 'routes/kiosk_routes.dart';
import 'routes/mcp_routes.dart';
import 'routes/me_routes.dart';
import 'routes/members_routes.dart';
import 'routes/money_routes.dart';
import 'routes/plan_routes.dart';
import 'routes/privacy_record_routes.dart';
import 'routes/profile_routes.dart';
import 'routes/project_routes.dart';
import 'routes/reservations_routes.dart';
import 'routes/service_fulfilment_routes.dart';
import 'routes/session_routes.dart';
import 'routes/stock_routes.dart';
import 'routes/take_on_routes.dart';
import 'routes/task_recorder_routes.dart';
import 'routes/vat_filing_profile_routes.dart';
import 'routes/workspace_routes.dart';
import 'shell/desk_frame.dart' show deskModalObserverProvider;
import 'shell/shell_routes.dart';
import 'start_page.dart';

export 'shell/shell_destinations.dart' show ShellBranch;

part 'router.g.dart';

// #1306 — ShellBranch lives beside the one destination list that uses it.

@Riverpod(keepAlive: true)
GoRouter router(Ref ref) {
  late final GoRouter router;
  // #1650 — a refresh re-asks the redirect about where the person IS
  // (entry_resumption.dart says why the reported location is not that).
  //
  // Never asked while a provider tells its change: the redirects read answers
  // worked out from several providers, some of which still hold what was before.
  // Read then, they are built from it and built again in the same round, which
  // Riverpod refuses. So every change is asked about once, after the round.
  var asking = false, gone = false;
  void reask() {
    if (asking) return;
    asking = true;
    scheduleMicrotask(() {
      asking = false;
      if (!ref.mounted) return;
      final keeper = ref.read(resumeKeeperProvider);
      // That read may end this router; its provider counts as mounted until it is built again.
      if (gone) return;
      keeper.reasking = true;
      // somebody signed out or sent away by a change did not choose to leave: open forms ask nothing
      LeaveGuards.sentAway(() => reaskRedirect(router));
      keeper.reasking = false;
      if (ref.read(openRightsProvider).whole) ref.read(pageWaitsProvider).settle(router);
      // Whoever may stay where they already are has arrived there only now.
      if (router.routerDelegate.currentConfiguration.isNotEmpty) spendOnArrival(router, ref);
    });
  }

  ref
    ..listen(authStateProvider, (_, _) => reask())
    ..listen(myWorkspacesProvider, (_, _) => reask())
    // Feature flags follow the ACTIVE workspace (#146): switching
    // profiles must re-evaluate the redirects even when the workspace
    // list itself did not change.
    // The set the redirects read, not the read it comes from: a listener of
    // that one is told while the set still holds the features of before.
    ..listen(enabledFeaturesSyncProvider, (_, _) => reask())
    // The role matrix and the twin live on the business's row, whose edit
    // does not read the membership below again. The row and not the rights
    // worked out from it: those also change while the roles are first read,
    // when nobody is sent away yet from the page they opened.
    ..listen(currentWorkspaceProvider.select((w) => w.value), (_, _) => reask())
    // Kiosk lock (0043): the active membership decides whether the app is
    // a wall tablet — re-evaluate when it resolves or changes.
    ..listen(myMemberProvider, (_, _) => reask())
    ..listen(activeWorkspaceIdProvider, (_, _) => reask()) // #1823
    // Whether the business has moved to another server, and whether the person looks into it all the same.
    ..listen(movedFactProvider, (_, _) => reask())
    // Kiosk gate: the accept/reject decision moves the pad between the
    // gate, the locked kiosk view, and the normal app.
    ..listen(kioskModeProvider, (_, _) => reask())
    // #751 — the consent gate reads the profile's accepted policy version:
    // re-evaluate when the profile resolves, and after an acceptance.
    ..listen(myProfileProvider, (_, _) => reask())
    ..listen(requiredPrivacyVersionProvider, (_, _) => reask()) // #1914
    ..listen(schemaCompatibilityProvider, (_, _) => reask()) // #1312
    ..listen(appFloorProvider, (_, _) => reask()) // #3726
    // #3729 — the installation hosting the workspace, judged on its own.
    ..listen(currentWorkspaceInstallationSchemaProvider, (_, _) => reask())
    // #1650 — the continuation restored from the device, or captured on
    // the way to sign-in: its destination is where sign-in returns to.
    ..listen(entryIntentsProvider, (_, _) => reask())
    // Where a cold start goes, once it is known (resume_places.dart).
    ..listen(startPlaceProvider, (_, _) => reask())
    // The start page of whoever waits for it (route_env.dart).
    ..listen(startPageProvider, (_, _) => reask())
    // Whoever was asked for a right before it was known (page_waits.dart).
    ..listen(openRightsProvider, (_, _) => reask());

  // #3065 — a screen opened with push shows its own address, so reload and
  // Back return to it and it can be shared.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  final env = RouteEnv(ref);
  final marker = ref.read(demoReloadMarkerProvider);
  final route = ref.read(openingRouteProvider);
  final handed = ref.read(handedOverRouteProvider);
  final recoverDemo = marker != null && needsDemoReloadEntry(marker.read(), route);
  final keeper = ref.read(resumeKeeperProvider);
  // The installation's answer about Me came after the first page and changed the route table: this router takes the place
  // of one the person already stands in, and opens there. What they asked for and what they wait for stay as they were.
  final stood = keeper.at;
  if (stood == null) {
    keeper
      ..awaitsHome = !recoverDemo && (route.path.isEmpty || route.path == kHomeAddress)
      ..openedByLink = route.path == kDefaultHome;
  }
  keeper.sentThere = true;
  router = GoRouter(
    // Before the business is read nobody's start page is known: the app opens
    // on the default location and goes on from there (route_env.dart).
    initialLocation: stood?.toString() ?? (recoverDemo ? '/demo' : handed?.toString() ?? kDefaultHome),
    overridePlatformDefaultLocation: stood != null || recoverDemo || handed != null,
    // #2142 — tells a live task recording that a window opened or
    // closed; does nothing while none is live.
    // #3603 — and the desk, which rests its navigation while a window
    // is open over the page.
    observers: [WindowObserver(taskObserver.windowChanged), ref.read(deskModalObserverProvider)],
    // #1650 — the rules live in route_policy.dart as a pure function over
    // facts; this closure only collects the facts and asks. Building them
    // reads; nothing here writes.
    redirect: (context, state) => appRedirect(env, state),
    // #4695 -- an address no route knows names itself and leads back, in the business's chrome
    errorBuilder: (context, state) => NotFoundPage(address: state.uri.toString()),
    routes: _pages(env),
  );
  ref.onDispose(() {
    gone = true;
    router.dispose();
  });
  TracePlace.pattern = () => currentPatternOf(router);
  // #1650 — the continuation is spent where the person arrives, and the
  // account's places are kept from there.
  void arrived() {
    // #4695 -- an address no route knows is not a place to arrive at, keep or resume: its page only names it
    if (router.routerDelegate.currentConfiguration.isEmpty) return;
    spendOnArrival(router, ref);
    keeper.arrive(router.state.uri);
    followFormatSurface(router, ref);
    ref.read(oldReadsProvider).pageShown(); // #5851
  }
  router.routerDelegate.addListener(arrived);
  ref.onDispose(() => router.routerDelegate.removeListener(arrived));
  // Never listen to the router's addresses here: the browser gives its own (Back, a link) to the first router that is
  // listened to, and while the Demo is open that has to be the Demo's. The reader of addresses tells the keeper.
  keeper.opens(router.routeInformationProvider.value);
  return router;
}

/// The pages of the app, each list from the feature that owns them. The order counts: of two patterns that fit an
/// address, the first one opens.
List<RouteBase> _pages(RouteEnv env) => [
  ...authRoutes(env),
  for (final page in openedPages) page.route(), // #2388
  ...meRoutes(env),
  ...kioskRoutes(env),
  ...workspaceRoutes(env),
  shellRoute(env),
  ...profileRoutes(env),
  ...helpRoutes(env),
  ...eventsRoutes(env),
  ...reservationsRoutes(env),
  ...planRoutes(env),
  ...directoryRoutes(env),
  ...membersRoutes(env),
  ...editorRoutes(env),
  ...mcpRoutes(env),
  ...taskRecorderRoutes(env),
  ...moneyRoutes(env),
  ...billingCustomerRoutes(env),
  ...accountingExportProfileRoutes(env),
  ...privacyRecordRoutes(env),
  ...takeOnRoutes(env),
  ...vatFilingProfileRoutes(env),
  ...sessionRoutes(env), // #3630
  ...stockRoutes(env),
  ...customerQuoteRoutes(env),
  ...customerOrderRoutes(env), // #4623
  ...projectRoutes(env), // #5012
  ...serviceFulfilmentRoutes(env),
];
