// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — feature route list: workspace entry (pending, onboarding, scan to join) and the workspace's own screens: conversation, library, documents, roles, settings, reports, BI, members, deployment.
// A route is one GoRoute and its RouteAccess here; router.dart only composes
// the lists.
import 'package:flutter/foundation.dart' show ValueKey;
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../core/ui/unsaved_changes_guard.dart' show LeaveGuards;
import '../../core/ui/wizard_navigation.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/money/presentation/screens/customer_links_screen.dart';
import '../../features/money/presentation/screens/devices_screen.dart';
import '../../features/plan/presentation/widgets/setup_places_step.dart';
import '../../features/stock/presentation/units_of_measure_screen.dart';
import '../../features/workspace/domain/bi_modules.dart';
import '../../features/workspace/domain/site_figures.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/report_editor/bi_report_editor_screen.dart';
import '../../features/workspace/presentation/screens/attention_screen.dart';
import '../../features/workspace/presentation/screens/availability_screen.dart';
import '../../features/workspace/presentation/screens/bi_screen.dart';
import '../../features/workspace/presentation/screens/colours_screen.dart';
import '../../features/workspace/presentation/screens/deployment_screen.dart';
import '../../features/workspace/presentation/screens/documents_screen.dart';
import '../../features/workspace/presentation/screens/features_screen.dart';
import '../../features/workspace/presentation/screens/kiosk_devices_screen.dart';
import '../../features/workspace/presentation/screens/nfc_config_screen.dart';
import '../../features/workspace/presentation/screens/onboarding_screen.dart';
import '../../features/workspace/presentation/screens/opening_days_screen.dart';
import '../../features/workspace/presentation/screens/payment_methods_screen.dart';
import '../../features/workspace/presentation/screens/pending_approval_screen.dart';
import '../../features/workspace/presentation/screens/questions_screen.dart';
import '../../features/workspace/presentation/screens/roles_of_space_screen.dart';
import '../../features/workspace/presentation/screens/roles_screen.dart';
import '../../features/workspace/presentation/screens/scan_join_screen.dart';
import '../../features/workspace/presentation/screens/setup_launch_screen.dart';
import '../../features/workspace/presentation/screens/setup_levels_screen.dart';
import '../../features/workspace/presentation/screens/setup_step_screen.dart';
import '../../features/workspace/presentation/screens/site_figures_page.dart';
import '../../features/workspace/presentation/screens/sites_screen.dart';
import '../../features/workspace/presentation/screens/what_you_can_do_screen.dart';
import '../../features/workspace/presentation/screens/wording_screen.dart';
import '../../features/workspace/presentation/screens/workspace_applications_screen.dart';
import '../../features/workspace/presentation/screens/workspace_code_screen.dart';
import '../../features/workspace/presentation/screens/workspace_library_screen.dart';
import '../../features/workspace/presentation/screens/workspace_settings_screen.dart';
import '../../features/workspace/presentation/widgets/conversation_thread_page.dart';
import '../../features/workspace/presentation/widgets/onboarding_host_gate.dart';
import '../../features/workspace/presentation/widgets/setup_desk.dart';
import '../../features/workspace/presentation/widgets/workspace_reports.dart';
import '../master_data/master_data_kinds.dart';
import '../master_data/master_data_page.dart';
import '../route_access.dart';
import '../route_env.dart';
import 'analysis_list_routes.dart';
import 'settings_values_routes.dart';
import 'setup_grow_pages.dart';
import 'setup_pages.dart';
import 'setup_run_pages.dart';

/// Routes of the workspace feature.
List<RouteBase> workspaceRoutes(RouteEnv env) => [
  ..._entryRoutes(env),
  ..._settingsRoutes(env),
  ..._configurationRoutes(env),
  ..._peopleRoutes(env),
];

List<RouteBase> _entryRoutes(RouteEnv env) {
  final onboardingNavigation = WizardNavigationController();
  return [
    GoRoute(
      path: '/pending',
      builder: (context, state) => const PendingApprovalScreen(),
    ),
    GoRoute(
      path: '/onboarding',
      onExit: (_, _) => env.ref.read(authStateProvider).value == null
          ? true
          : onboardingNavigation.requestExit(),
      // #2562 C2c -- create on the enrolled host chosen (`host`), guarded;
      // another host is another screen state, never the same one.
      builder: (context, state) {
        final host = state.uri.queryParameters['host'] ?? '';
        return OnboardingHostGate(
          key: ValueKey('onboarding:$host'),
          host: host.isEmpty ? null : host,
          builder: (hostLabel) => OnboardingScreen(
            navigation: onboardingNavigation,
            joinFirst: state.uri.queryParameters['join'] == '1',
            hostLabel: hostLabel,
          ),
        );
      },
    ),
    // Deep links from WhatsApp-mirrored messages (0106): the message
    // itself, a referenced reservation, a referenced space. All ride
    // the memberNotifications gate the messenger rides.
    // #821 — a conversation as a page, deep-linkable; a ROOT route like
    // /res/:id, so it covers the bottom bar and never collides with the
    // shell branch's own page key.
    GoRoute(
      path: '/conversation/:conversationId',
      // #1151 — the deep links ride the memberNotifications gate the
      // comment above always claimed; now the route does too.
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.memberNotifications]),
      ),
      builder: (context, state) => ConversationThreadPage(
        conversationId: state.pathParameters['conversationId'] ?? '',
      ),
    ),
    GoRoute(
      path: '/workspace-code',
      redirect: env.guard(
        const RouteAccess(permission: WorkspacePermission.manageConfiguration),
      ),
      builder: (context, state) => const WorkspaceCodeScreen(),
    ),
    GoRoute(
      path: '/scan-join',
      builder: (context, state) => const ScanJoinScreen(),
    ),
    GoRoute(
      path: '/applications',
      builder: (context, state) => const WorkspaceApplicationsScreen(),
    ),
  ];
}

List<RouteBase> _settingsRoutes(RouteEnv env) {
  return [
    GoRoute(
      // #1120 — the workspace library.
      path: '/library',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.workspaceLibrary],
          to: '/workspace-settings',
        ),
      ),
      builder: (context, state) => const WorkspaceLibraryScreen(),
    ),
    // The workspace document library (#500) — every member, gated by
    // the documents feature; RLS decides which rows each role sees.
    GoRoute(
      path: '/documents',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.documents]),
      ),
      builder: (context, state) => const DocumentsScreen(),
    ),
    GoRoute(
      path: '/roles',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.roleManagement]),
      ),
      builder: (context, state) => const RolesScreen(),
    ),
    // #945 — the workspace's sites.
    GoRoute(
      path: '/settings/sites',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.multiSite],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const SitesScreen(),
    ),
    // #1277 — the words this space uses instead of the product's.
    GoRoute(
      path: '/settings/wording',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.workspaceVocabulary],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const WordingScreen(),
    ),
    // #1289 — the colour this space gives the app.
    GoRoute(
      path: '/settings/colours',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.workspaceBranding],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const ColoursScreen(),
    ),
    // #1528 — the roles this space defines for itself.
    GoRoute(
      path: '/settings/roles-of-this-space',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.customRoles],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const RolesOfSpaceScreen(),
    ),
    // #1288 — the questions this space asks its members.
    GoRoute(
      path: '/settings/questions',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.customFields],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const QuestionsScreen(),
    ),
    // #4442 — the units of measure of this business and their conversions.
    // #4485 — always reachable: the pickers read the units whether or not
    // the units feature is on, which governs their advanced uses only.
    GoRoute(
      path: Routes.settingsUnits,
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.workspaceSettings,
          to: '/settings',
        ),
      ),
      builder: (context, state) => const UnitsOfMeasureScreen(),
    ),
    ...settingsValuesRoutes(env),
    _customerLinksRoute(env), // #4168
    GoRoute(
      path: Routes.settingsDevices,
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterEmbeddedTerminal], permission: WorkspacePermission.workspaceSettings, to: '/settings'),
      ),
      builder: (context, state) => const DevicesScreen(), // #4466 the till boards
    ),
    // #4485 — every kind of master data, each opening its own screen: for
    // whoever may open at least one of them.
    GoRoute(
      path: Routes.settingsMasterData,
      redirect: env.guard(
        RouteAccess(
          when: (c) => masterDataKindsFor(c.featureEnabled, c.permissions).isNotEmpty,
          to: '/settings',
        ),
      ),
      builder: (context, state) => const MasterDataPage(),
    ),
    GoRoute(
      path: '/reports',
      redirect: env.guard(
        RouteAccess(
          when: (c) => workspaceReportsAvailable(
            c.enabledFeatures,
            c.permissions,
            isAdmin: c.isAdmin,
          ),
          to: '/settings',
        ),
      ),
      builder: (context, state) => WorkspaceSettingsScreen(
        reportsOnly: true,
        reportSection: state.uri.queryParameters['section'],
      ), // #2313
    ),
    GoRoute(
      path: '/availability',
      redirect: env.guard(
        const RouteAccess(
          // #3550 — today its hours and rules serve place bookings only.
          features: [WorkspaceFeature.placeBooking],
          permission: WorkspacePermission.workspaceSettings,
        ),
      ),
      builder: (context, state) => const AvailabilityScreen(),
    ),
  ];
}

List<RouteBase> _configurationRoutes(RouteEnv env) {
  return [
    GoRoute(
      path: Routes.openingDays,
      redirect: env.guard(
        const RouteAccess(
          // #3631 -- the closure days are the business's: a place booking or a timetable reads them.
          permission: WorkspacePermission.workspaceSettings,
          when: _placesOrSessions,
        ),
      ),
      builder: (context, state) => const OpeningDaysScreen(),
    ),
    GoRoute(
      path: '/nfc-config',
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.operateKiosk,
          features: [WorkspaceFeature.nfcBadges],
        ),
      ),
      builder: (context, state) => const NfcConfigScreen(),
    ),
    // #3675 — the business's kiosks: this device's enrolment, where badge
    // sign-in works, and the devices with their revoke.
    GoRoute(
      path: '/badge-kiosks',
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.operateKiosk,
          features: [WorkspaceFeature.kioskEnrolment],
          bypass: RoleBypass.owner,
        ),
      ),
      builder: (context, state) => const KioskDevicesScreen(),
    ),
    // The workspace's manual payment methods (#486) — #4655: for who manages the integrations (and the owner, who
    // holds every right), as the server's workspaces_delegated_columns lets them write payment_instructions.
    GoRoute(
      path: '/payment-methods',
      onExit: (_, _) => LeaveGuards.mayLeave(), // #4686 a menu entry, a link or the browser asks as Back does
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.manageIntegrations,
          features: [WorkspaceFeature.moneyTab],
          to: '/money',
        ),
      ),
      builder: (context, state) => const PaymentMethodsScreen(),
    ),
    // The workspace's VAT rates (0072) — owner-only, like the identity
    // they belong to.
    // Periodic VAT declarations (#534) — owner-only, needs invoicing
    // AND the vatDeclarations feature; the screen gates the regime.
    // #988/#990 — the deployment between the two sides of a pair:
    // the feature, a deploy permission, and a twin to deploy to.
    GoRoute(
      path: '/deployment',
      redirect: env.guard(
        RouteAccess(
          features: const [WorkspaceFeature.deployments],
          permission: WorkspacePermission.deployToDev,
          when: (c) => c.hasPairedTwin,
          to: '/settings',
        ),
      ),
      builder: (context, state) => const DeploymentScreen(),
    ),
    GoRoute(
      path: '/features',
      redirect: env.guard(
        const RouteAccess(permission: WorkspacePermission.manageConfiguration),
      ),
      builder: (context, state) => FeaturesScreen(
        asked: FeaturesScreen.featureNamed(state.uri.queryParameters[FeaturesScreen.featureQuery]),
      ),
    ),
    GoRoute(
      path: '/workspace-settings',
      onExit: (_, _) => LeaveGuards.mayLeave(), // #4686 a menu entry, a link or the browser asks as Back does
      redirect: env.guard(
        const RouteAccess(permission: WorkspacePermission.workspaceSettings),
      ),
      builder: (context, state) => const WorkspaceSettingsScreen(),
    ),
  ];
}

List<RouteBase> _peopleRoutes(RouteEnv env) {
  return [
    // #1247 — one place that answers "does anything need me?".
    // Appended last: route pins are positional.
    GoRoute(
      path: '/attention',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.decisionSurface],
        ),
      ),
      builder: (context, state) => const AttentionScreen(),
    ),
    // #2869 — the setup guide: one task list from creation to opening.
    // #3629 — its pages are addresses under it: on the desk the guide
    // draws them beside its steps, elsewhere each is a page of its own.
    GoRoute(
      path: '/setup',
      // on a wide window the guide's own address shows a step as well
      onExit: (_, _) => leaveSetupStep(env),
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.setupGuide],
          permission: WorkspacePermission.manageConfiguration,
          to: '/workspace-settings',
        ),
      ),
      builder: (context, state) =>
          SetupGuidePage(pageFor: setupPageFor, mayLeave: setupStepNavigation.requestExit),
      routes: [
        // #2868 — what the space does: a level per process from plain answers.
        GoRoute(
          path: 'levels',
          pageBuilder: (context, state) =>
              setupPage(context, state, const SetupLevelsScreen()),
        ),
        // #2876 — check the answers and go live.
        GoRoute(
          path: 'launch',
          pageBuilder: (context, state) =>
              setupPage(context, state, const SetupLaunchScreen()),
        ),
        // #2870 — one step of the guide: its form beside what members will
        // see. Every way out of it asks the step first (#3629).
        GoRoute(
          path: 'step/:id',
          onExit: (_, _) => leaveSetupStep(env),
          // The screen is built here (the feature audit reads which screens
          // a route builds) and in `setupPageFor` for the desk: the same.
          pageBuilder: (context, state) => setupPage(
            context,
            state,
            SetupStepScreen(
              stepId: state.pathParameters['id'] ?? '',
              placesStep: SetupPlacesStep.new,
              runPages: setupRunPages,
              growPages: setupGrowPages,
              moneyRecorded: setupMoneyRecorded,
              navigation: setupStepNavigation,
            ),
          ),
        ),
      ],
    ),
    // #1923 — Business analytics: only with a module this reader may see.
    GoRoute(
      path: '/bi',
      redirect: env.guard(
        RouteAccess(
          when: (c) => biAvailable(
            features: c.enabledFeatures,
            permissions: c.permissions,
          ),
        ),
      ),
      builder: (context, state) => const BiScreen(),
      routes: [
        ...analysisListRoutes(env),
        // #2580 — a saved report in its editor; Back returns to the
        // analytics page it was opened from.
        GoRoute(
          path: 'report/:id',
          redirect: env.guard(
            const RouteAccess(
              features: [WorkspaceFeature.biReportDesigner],
              permission: WorkspacePermission.viewAnalytics,
              to: '/bi',
            ),
          ),
          builder: (context, state) =>
              BiReportEditorScreen(viewId: state.pathParameters['id']!),
        ),
      ],
    ),
    // the figures of the sites side by side, for whoever may read one of them
    GoRoute(
      path: Routes.siteFigures,
      redirect: env.guard(RouteAccess(when: (c) => openSiteFigures(c.enabledFeatures, c.permissions).isNotEmpty)),
      builder: (context, state) => const SiteFiguresPage(),
    ),
    // #3618 — '/members' and its records are in members_routes.dart, after
    // '/members/managed' and '/members/privacy', so ':id' never takes them.
    // #2085 — what my roles give me here (or, for whoever administers
    // members or roles, what someone else's give them).
    GoRoute(
      path: '/settings/what-you-can-do',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.roleAssignment],
          to: '/settings',
        ),
      ),
      builder: (context, state) =>
          WhatYouCanDoScreen(memberId: state.uri.queryParameters['member']),
    ),
  ];
}

/// #4168 — the customer links other businesses asked of this one; its admin
/// answers (the server reads them to an admin only).
GoRoute _customerLinksRoute(RouteEnv env) => GoRoute(
  path: Routes.settingsCustomerLinks,
  redirect: env.guard(
    const RouteAccess(
      permission: WorkspacePermission.manageMembers,
      to: '/settings',
    ),
  ),
  builder: (context, state) => const CustomerLinksScreen(),
);

/// #3631 -- a business that books places or gives sessions has closure days.
bool _placesOrSessions(AccessContext c) =>
    c.featureEnabled(WorkspaceFeature.placeBooking) || c.featureEnabled(WorkspaceFeature.sessions);
