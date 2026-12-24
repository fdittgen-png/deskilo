// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — feature route list: the account and settings routes of the profile feature, the server screens and the schema update.
// A route is one GoRoute and its RouteAccess here; router.dart only composes
// the lists.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/backend/backend_uri.dart';
import '../../core/navigation/routes.dart';
import '../../features/auth/presentation/screens/app_update_screen.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/auth/providers/sign_out.dart';
import '../../features/me/presentation/me_data_tab.dart';
import '../../features/me/providers/personal_shell_providers.dart';
import '../../features/money/presentation/widgets/my_membership_plan_tile.dart';
import '../../features/profile/presentation/screens/backend_screen.dart';
import '../../features/profile/presentation/screens/consent_screen.dart';
import '../../features/profile/presentation/screens/developer_screen.dart';
import '../../features/profile/presentation/screens/new_instance_screen.dart';
import '../../features/profile/presentation/screens/personal_info_screen.dart';
import '../../features/profile/presentation/screens/privacy_screen.dart';
import '../../features/profile/presentation/screens/profiles_screen.dart';
import '../../features/profile/presentation/screens/schema_update_screen.dart';
import '../../features/profile/presentation/screens/settings_screen.dart';
import '../../features/profile/presentation/widgets/regional_formats_section.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/presentation/screens/organisation_overview_screen.dart';
import '../desk_businesses/businesses_summary_page.dart';
import '../master_data/master_data_kinds.dart';
import '../members_entry.dart';
import '../route_access.dart';
import '../route_env.dart';
import '../schema_gate.dart';
import 'me_adapters.dart';

/// Routes of the profile feature.
List<RouteBase> profileRoutes(RouteEnv env) {
  return [
    GoRoute(
      path: '/settings',
      builder: (context, state) => SettingsScreen(
        masterDataOpens: (features, held) => masterDataKindsFor(features.contains, held).isNotEmpty,
        membersEntry: membersEntry,
        membershipPlan: (memberId) => MyMembershipPlanTile(memberId: memberId),
      ),
    ),
    GoRoute(
      path: '/profiles',
      // #2552 — under the personal shell the memberships are /me/spaces.
      redirect: (context, state) => personalShellAdapter(env, state),
      builder: (context, state) => const ProfilesScreen(),
    ),
    // #780 — which Supabase instance this device talks to. Outside the
    // workspace shell on purpose: it must be reachable when no
    // workspace can be loaded, which is exactly when it is needed.
    // #977 — the instance wizard, beside the server screen it serves.
    GoRoute(
      // #1650 — its instanceWizard boundary is the policy's: a
      // workspace's flag, applied only when there is a workspace.
      path: '/server/new-instance',
      builder: (context, state) => const NewInstanceScreen(),
    ),
    GoRoute(
      path: '/server',
      builder: (context, state) => BackendScreen(
        candidate: state.extra is BackendDescriptor
            ? state.extra! as BackendDescriptor
            : null,
      ),
    ),
    GoRoute(
      // No owner guard (#144): developer mode is local diagnostics,
      // available to every member.
      path: '/developer',
      builder: (context, state) => const DeveloperScreen(),
    ),
    GoRoute(
      // #751 — the GDPR consent; ?review=1 reads it without the gate.
      path: '/consent',
      builder: (context, state) =>
          ConsentScreen(review: state.uri.queryParameters['review'] == '1'),
    ),
    GoRoute(
      // #719 — Privacy & data: who can see my data, who did, export,
      // erasure, the policy. Every member; the tools inside are gated.
      path: '/privacy',
      // #2557 C4 — under the personal shell, export lives in My data.
      builder: (context, state) => PrivacyScreen(
        myDataPath: env.ref.read(personalShellEnabledProvider)
            ? meDataRoute(view: MeDataView.profile)
            : null,
      ),
    ),
    GoRoute(
      // #4057 — the same page from a business's sidebar, inside its shell.
      path: '/business-privacy',
      builder: (context, state) => PrivacyScreen(
        myDataPath: env.ref.read(personalShellEnabledProvider)
            ? meDataRoute(view: MeDataView.profile)
            : null,
      ),
    ),
    GoRoute(
      // #734 — Region & formats as a screen of its own.
      path: '/formats',
      // #1151 — gated like every feature-owned route.
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.regionalFormats],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const RegionalFormatsScreen(),
    ),
    // #3697 — the person's own Region & formats, from Me: no business and no
    // feature needed (the formats apply on every personal surface).
    GoRoute(
      path: '/me/formats',
      builder: (context, state) => const RegionalFormatsScreen(),
    ),
    // #886 — the person's identity as the documents print it.
    GoRoute(
      path: '/settings/personal-info',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.personalInfo],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const PersonalInfoScreen(),
    ),
    // #4007 — an organisation's houses side by side: it spans businesses,
    // so it is the account's own page, never one business's.
    GoRoute(
      path: '/organisation/:id/overview',
      builder: (context, state) =>
          OrganisationOverviewScreen(organisationId: state.pathParameters['id']!),
    ),
    // #4621 — every business the person runs, the page they open on: across businesses, the account's own page.
    GoRoute(
      path: Routes.businesses,
      redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.businessesSummary])),
      builder: (context, state) => const BusinessesSummaryPage(),
    ),
    // #1312 — where a server older than this app sends every route.
    GoRoute(
      path: kSchemaUpdateRoute,
      // the account's exits are composed here, so the profile feature stays off the auth providers
      builder: (context, state) => Consumer(
        builder: (context, ref, _) => SchemaUpdateScreen(
          signedIn: ref.watch(authStateProvider).value != null,
          onSignOut: () => signOutAndForget(ref),
        ),
      ),
    ),
    // #3726 — where an installation that accepts only newer apps sends
    // every route.
    GoRoute(
      path: kAppUpdateRoute,
      builder: (context, state) => const AppUpdateScreen(),
    ),
  ];
}
