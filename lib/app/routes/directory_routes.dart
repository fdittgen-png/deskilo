// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — feature route list: discovery, connections, the account messenger and the public page editor.
// A route is one GoRoute and its RouteAccess here; router.dart only composes
// the lists.
import 'package:go_router/go_router.dart';

import '../../core/ui/unsaved_changes_guard.dart' show LeaveGuards;
import '../../features/directory/presentation/account_messenger_screen.dart';
import '../../features/directory/presentation/availability_search_screen.dart';
import '../../features/directory/presentation/connections_screen.dart';
import '../../features/directory/presentation/directory_screen.dart'
    as discovery;
import '../../features/directory/presentation/public_page_editor.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/instance_providers.dart';
import '../route_access.dart';
import '../route_env.dart';
import 'me_adapters.dart';

/// Routes of the directory feature.
List<RouteBase> directoryRoutes(RouteEnv env) {
  return [
    GoRoute(
      path: '/discover',
      builder: (context, state) => const discovery.DirectoryScreen(),
    ),
    // #2833 -- the person's search of the listed businesses' availability, while the installation offers it.
    GoRoute(
      path: '/discover-availability',
      redirect: (context, state) => env.ref.read(
            installationFeatureOnProvider(WorkspaceFeature.availabilitySearch),
          )
          ? null
          : '/discover',
      builder: (context, state) => const AvailabilitySearchScreen(),
    ),
    GoRoute(
      path: '/connections',
      // #2552 — under the personal shell this lives at /me/account/connections.
      redirect: (context, state) => personalShellAdapter(env, state),
      builder: (context, state) => const ConnectionsScreen(),
    ),
    GoRoute(
      path: '/account-messages',
      // #2552 — under the personal shell: /me/messages/new or /me/messages/:ref.
      redirect: (context, state) => personalShellAdapter(env, state),
      builder: (context, state) => AccountMessengerScreen(
        source: state.uri.queryParameters['source'] ?? '',
        recipient: state.uri.queryParameters['recipient'],
        name: state.uri.queryParameters['name'] ?? '',
      ),
    ),
    GoRoute(
      path: '/settings/public-page',
      onExit: (_, _) => LeaveGuards.mayLeave(), // #5148 any way out asks as Back does
      redirect: env.guard(
        // #3870 — the owner reaches the editor whatever the flag says: a
        // withdrawn page is prepared here for its next publication.
        const RouteAccess(
          bypass: RoleBypass.owner,
          to: '/profiles',
        ),
      ),
      builder: (context, state) => const PublicPageEditor(),
    ),
  ];
}
