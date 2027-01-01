// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/navigation/routes.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/widgets/environment_tile.dart';
import '../../../workspace/presentation/widgets/workspace_reports.dart';
import 'settings_task_section.dart';

/// #1307 S3 — what used to be one Administration block, split by the
/// decision a reader came to make (`docs/ux/SETTINGS_OWNERSHIP.md`):
///
///   * **This workspace** — how the space works: identity, hours, prices,
///     documents, validation, features;
///   * **Administration** — running its people and devices;
///   * **Governance** — what the space *is*: roles, deployment, environment.
///
/// Every tile asks the permission matrix — the question its route and the
/// server ask — never `isOwner || canAdminister`. A section whose tiles are
/// all hidden shows no header either, so a plain member meets none of them.
/// #3550 — a place tile: the places are on, [perm] is held and, when named,
/// [also] is on too.
bool _onPlaces(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> perms,
  WorkspacePermission perm, [
  WorkspaceFeature? also,
]) =>
    features.contains(WorkspaceFeature.placeBooking) &&
    perms.contains(perm) &&
    (also == null || features.contains(also));

/// What the business is and the person may do in it: administer, say whether it is real, a twin space, master data that opens (#4737).
typedef SettingsWorkspaceFacts = ({bool canAdminister, bool declaresKind, bool hasTwin, bool masterData, ({String route, String title})? members});

List<Widget> workspaceSettingsTiles(
  BuildContext context,
  WidgetRef ref, {
  required AppLocalizations l10n,
  required Set<WorkspacePermission> perms,
  required Set<WorkspaceFeature> features,
  required SettingsWorkspaceFacts facts,
}) {
  final (:canAdminister, :declaresKind, :hasTwin, :masterData, :members) = facts;
  final workspace = _workspaceSectionTiles(context, l10n, perms, features, canAdminister: canAdminister, masterData: masterData);

  final administration = <Widget>[
    // Admins reach member management too (0044); owner-only controls gate
    // inside the screen, which still decides on canAdminister.
    // The menu's own entry, for whoever holds a right that opens one of its pages.
    if (members != null)
      ListTile(
        key: const ValueKey('settings-workspace-sections-members-title'),
        leading: const Icon(Icons.group_outlined),
        title: Text(members.title),
        onTap: () => context.push(members.route),
      ),
    if (perms.contains(WorkspacePermission.manageIntegrations) &&
        features.contains(WorkspaceFeature.onlinePayments))
      ListTile(
        key: const ValueKey('settings-workspace-sections-pay-config-title'),
        leading: const Icon(Icons.credit_card_outlined),
        title: Text(l10n.payConfigTitle),
        onTap: () => context.push(Routes.paymentConfig),
      ),
    if (perms.contains(WorkspacePermission.operateKiosk) &&
        features.contains(WorkspaceFeature.nfcBadges))
      ListTile(
        key: const ValueKey('settings-workspace-sections-nfc-config-title'),
        leading: const Icon(Icons.contactless_outlined),
        title: Text(l10n.nfcConfigTitle),
        onTap: () => context.push(Routes.nfcConfig),
      ),
    // #945 — the workspace's sites, for those who manage them.
    if (perms.contains(WorkspacePermission.manageSites) &&
        features.contains(WorkspaceFeature.multiSite))
      ListTile(
        key: const ValueKey('settings-sites'),
        leading: const Icon(Icons.location_city_outlined),
        title: Text(l10n.featureMultiSite),
        subtitle: Text(l10n.sitesSubtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () => context.push(Routes.settingsSites),
      ),
    if (perms.contains(WorkspacePermission.manageConfiguration))
      ListTile(
        key: const ValueKey('settings-workspace-sections-workspace-code-title'),
        leading: const Icon(Icons.qr_code_2),
        title: Text(l10n.workspaceCodeTitle),
        onTap: () => context.push(Routes.workspaceCode),
      ),
  ];

  final governance = <Widget>[
    // #513 — the role→permission matrix, for whoever holds manageRoles: the
    // route asks the same permission (route_access.dart).
    if (perms.contains(WorkspacePermission.manageRoles) && features.contains(WorkspaceFeature.roleManagement))
      ListTile(
        key: const ValueKey('settings-roles'),
        leading: const Icon(Icons.admin_panel_settings_outlined),
        title: Text(l10n.rolesTitle),
        onTap: () => context.push(Routes.roles),
      ),
    // #990 — deploying between the two sides of the pair: the question the
    // /deployment route asks, word for word.
    if (features.contains(WorkspaceFeature.deployments) &&
        perms.contains(WorkspacePermission.deployToDev) &&
        hasTwin)
      ListTile(
        key: const ValueKey('settings-deployment'),
        leading: const Icon(Icons.rocket_launch_outlined),
        title: Text(l10n.deploymentTitle),
        onTap: () => context.push(Routes.deployment),
      ),
    // #917 — is this space real? For its owner or co-owner, who configures it.
    if (declaresKind) const WorkspaceEnvironmentTile(),
  ];

  List<Widget> section(String id, String title, List<Widget> tiles) => tiles.isEmpty
      ? const []
      : [SettingsTaskSection(id: id, title: title, initiallyExpanded: id == _workspaceSection, children: tiles)];

  return [
    ...section(_workspaceSection, l10n.settingsSectionWorkspace, workspace),
    ...section(
        'administration', l10n.settingsSectionAdministration, administration),
    ...section('governance', l10n.settingsSectionGovernance, governance),
  ];
}

/// A money tile: its permission held, and the money feature on, as its
/// route asks.
bool _moneyMay(
  Set<WorkspacePermission> perms,
  Set<WorkspaceFeature> features,
  WorkspacePermission permission,
) => perms.contains(permission) && features.contains(WorkspaceFeature.moneyTab);

/// #3282 — Manage workspace opens with the menu's own door.
Widget? _configureTile(
  BuildContext context,
  AppLocalizations l10n,
  Set<WorkspacePermission> perms,
  Set<WorkspaceFeature> features,
) {
  final route = configureWorkspaceRoute(
    permissions: perms,
    features: features,
    setupOpen: features.contains(WorkspaceFeature.setupGuide),
  );
  if (route == null) return null;
  return ListTile(
    key: const ValueKey('settings-configure-workspace'),
    leading: const Icon(Icons.tune_outlined),
    title: Text(l10n.configureWorkspaceTitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => context.push(route),
  );
}

/// The settings section that opens expanded.
const _workspaceSection = 'workspace';

/// #1307 S3 -- the tiles of the "This workspace" section: how the space works.
List<Widget> _workspaceSectionTiles(
  BuildContext context,
  AppLocalizations l10n,
  Set<WorkspacePermission> perms,
  Set<WorkspaceFeature> features, {
  required bool canAdminister,
  required bool masterData,
}) => <Widget>[
    ?_configureTile(context, l10n, perms, features),
    if (workspaceReportsAvailable(features, perms, isAdmin: canAdminister))
      ListTile(key: const ValueKey('settings-reports'),
        leading: const Icon(Icons.summarize_outlined),
        title: Text(l10n.uxReportsTitle),
        onTap: () => context.push(Routes.reports)),
    // #4737 -- the business's master data, here as in the menu
    if (masterData)
      ListTile(key: const ValueKey('settings-master-data'),
        leading: const Icon(Icons.dataset_outlined),
        title: Text(l10n.deploymentKindMasterData),
        onTap: () => context.push(Routes.settingsMasterData)),
    if (perms.contains(WorkspacePermission.workspaceSettings))
      ListTile(key: const ValueKey('settings-workspace-sections-workspace-settings-title'),
        leading: const Icon(Icons.business_outlined),
        title: Text(l10n.workspaceSettingsTitle),
        onTap: () => context.push(Routes.workspaceSettings),
      ),
    if (_onPlaces(features, perms, WorkspacePermission.workspaceSettings))
      ListTile(
        key: const ValueKey('settings-workspace-sections-availability-title'),
        leading: const Icon(Icons.event_busy_outlined),
        title: Text(l10n.availabilityTitle),
        onTap: () => context.push(Routes.availability),
      ),
    if (_moneyMay(perms, features, WorkspacePermission.manageBilling))
      ListTile(
        key: const ValueKey('settings-workspace-sections-billing-title'),
        leading: const Icon(Icons.payments_outlined),
        title: Text(l10n.billingTitle),
        onTap: () => context.push(Routes.billing),
      ),
    if (perms.contains(WorkspacePermission.manageServices) &&
        features.contains(WorkspaceFeature.services))
      ListTile(
        key: const ValueKey('settings-workspace-sections-services-title'),
        leading: const Icon(Icons.local_cafe_outlined),
        title: Text(l10n.servicesTitle),
        onTap: () => context.push(Routes.services),
      ),
    // Accessory catalog (#167): owner AND admins, per the epic #163
    // decision. The screen still gates its actions on canAdminister, so
    // the tile asks the same until the screen adopts the matrix.
    if (_onPlaces(
      features,
      perms,
      WorkspacePermission.manageServices,
      WorkspaceFeature.accessorySupplements,
    ))
      ListTile(
        key: const ValueKey('settings-workspace-sections-accessories-title'),
        leading: const Icon(Icons.devices_other_outlined),
        title: Text(l10n.accessoriesTitle),
        onTap: () => context.push(Routes.accessories),
      ),
    // #2301: invoice operations and Reports have distinct destinations.
    if (perms.contains(WorkspacePermission.viewFinances) &&
        features.contains(WorkspaceFeature.invoicing))
      ListTile(
        key: const ValueKey('settings-billing-reports'),
        leading: const Icon(Icons.receipt_long_outlined),
        title: Text(l10n.featureInvoicing),
        onTap: () => context.push(Routes.invoices),
      ),
    // #925 — one screen for every number series.
    if (perms.contains(WorkspacePermission.manageBilling) &&
        features.contains(WorkspaceFeature.numberSequences))
      ListTile(
        key: const ValueKey('settings-number-sequences'),
        leading: const Icon(Icons.format_list_numbered_outlined),
        title: Text(l10n.numberSequencesTitle),
        subtitle: Text(
          l10n.numberSequencesSubtitle,
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () => context.push(Routes.settingsNumberSequences),
      ),
    // #486 — the manual payment methods members see on an unpaid statement.
    if (_moneyMay(perms, features, WorkspacePermission.manageIntegrations))
      ListTile(
        key: const ValueKey('settings-payment-methods'),
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: Text(l10n.paymentInstructionsTitle),
        onTap: () => context.push(Routes.paymentMethods),
      ),
    if (perms.contains(WorkspacePermission.manageValidation))
      ListTile(
        key: const ValueKey('settings-workspace-sections-validation-title'),
        leading: const Icon(Icons.fact_check_outlined),
        title: Text(l10n.validationTitle),
        onTap: () => context.push(Routes.validation),
      ),
    // The Features entry is always reachable to whoever configures the
    // space, so a module switched off can be switched back on (#146).
    if (perms.contains(WorkspacePermission.manageConfiguration))
      ListTile(
        key: const ValueKey('settings-workspace-sections-features-title'),
        leading: const Icon(Icons.toggle_on_outlined),
        title: Text(l10n.featuresTitle),
        onTap: () => context.push(Routes.features),
      ),
  ];
