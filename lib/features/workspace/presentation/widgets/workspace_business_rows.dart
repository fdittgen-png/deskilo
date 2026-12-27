// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first section of the workspace's settings: what kind of business it is
// and whom it is linked with. Every row opens a page or a task of its own, so
// the section holds no field of the page's form.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_hint.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../directory/presentation/admin_visibility_tile.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_providers.dart';
import 'business_icon_tile.dart';
import 'business_kind_sheet.dart';
import 'business_link_tiles.dart';
import 'local_setup_views.dart';
import 'organisation_sheet.dart';

/// The rows of the section "Business" of [workspace], the page's tip first.
class WorkspaceBusinessRows extends ConsumerWidget {
  const WorkspaceBusinessRows({required this.workspace, required this.helpTopic, super.key});

  final Workspace workspace;
  final String helpTopic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final owner = ref.watch(myMemberProvider).value?.actsAsOwner ?? false;
    final organisation = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.organisation);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HelpHint(HelpHintId.workspaceSettings),
        Text(workspace.name, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        const BusinessIconTile(),
        const AdminVisibilityTile(),
        const BusinessKindTile(),
        BusinessLinkTiles(helpTopic: helpTopic),
        if (owner && organisation)
          ListTile(
            key: const ValueKey('workspace-settings-organisation'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.organisationTitle),
            leading: const Icon(Icons.account_tree_outlined),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => OrganisationSheet.openAndEnter(context, ref, workspace),
          ),
        if (owner)
          ListTile(
            key: const ValueKey('workspace-settings-portal-publication'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.portalPublication),
            leading: const Icon(Icons.public),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.settingsPublicPage),
          ),
        ...setupReadinessCards(workspace.id),
        // last: the single values of the whole business, each of them found by its section or by the filter
        if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.configurableSettings))
          ListTile(
            key: const Key('workspaceSettingsConfigurable'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.settingsWorkspaceTitle),
            leading: const Icon(Icons.tune_outlined),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.settingsValues),
          ),
      ],
    );
  }
}
