// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/text/initials.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/row_sign.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../directory/presentation/account_portal_entry.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/site.dart';
import '../../../workspace/domain/workspace.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_overview.dart';
import '../../../workspace/presentation/member_admin_actions.dart';
import '../../../workspace/presentation/member_labels.dart';
import '../../../workspace/presentation/widgets/application_requests_entry.dart';
import '../../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../widgets/pair_card.dart';
import '../widgets/platform_tools_entries.dart';
import '../widgets/workspace_owners_sheet.dart';

/// Profile switcher à la tankstellen (#89): each membership is a profile —
/// a workspace plus the role held there. The active profile shapes the
/// whole app; the choice persists across restarts.
class ProfilesScreen extends ConsumerWidget {
  const ProfilesScreen({super.key});

  Widget _workspaceCard(
    BuildContext context,
    WidgetRef ref,
    Workspace workspace,
    List<Member> memberships,
    String? activeId,
    String? defaultId,
  ) {
    final l10n = context.l10n;
        final member = memberships
            .where((m) => m.workspaceId == workspace.id)
            .firstOrNull;
        final isActive = workspace.id == activeId;
        final start = _opensFirst(context, ref, workspace, isDefault: workspace.id == defaultId);
        final active = isActive
            ? Icon(
                Icons.check_circle,
                color: Theme.of(context).colorScheme.primary,
                semanticLabel: l10n.profilesActive,
              )
            : null;
        final select = isActive
            ? null
            : () => ref.read(activeWorkspaceIdProvider.notifier).select(workspace.id);
        final sites = member != null &&
            effectiveFeatures(resolveEnabledFeatures(workspace.featureFlags))
                .contains(WorkspaceFeature.multiSite);
        if (Theme.of(context).extension<MeTokens>() case final t?) {
          final hue = t.sourceHueOf(workspace.id);
          return MeEntry(
            key: ValueKey('profiles-environment-dev-${workspace.id}'),
            title: workspace.name,
            hue: hue,
            open: isActive,
            face: WorkspaceAvatar(workspace: workspace),
            lines: [
              Text([
                if (member != null) memberRoleLabel(l10n, member),
                if (workspace.isDevelopment) l10n.meTestBusiness,
              ].join(' · ')),
              if (sites) _HomeSiteLine(member: member),
            ],
            button: Row(mainAxisSize: MainAxisSize.min, children: [?active, start]),
            onTap: select,
          );
        }
        return Card(
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          color: isActive ? Theme.of(context).colorScheme.surfaceContainer : null,
          child: ListTile(
            key: ValueKey('profiles-environment-dev-${workspace.id}'),
            contentPadding: AppSpacing.lgAll,
            // #917 — the environment, at a glance and before
            // the tap: green is a real workspace, orange one to
            // try things out in. Colour alone never carries a
            // state (spec §11), so a test says so in words too; a
            // real one stands without a mark.
            leading: _TestHint(
              isTest: workspace.isDevelopment,
              child: CircleAvatar(
                key: ValueKey('profile-env-${workspace.id}'),
                backgroundColor: workspace.isDevelopment
                    ? AppEnvironmentColors.developmentOf(
                        Theme.of(context).brightness)
                    : AppEnvironmentColors.productionOf(
                        Theme.of(context).brightness),
                foregroundColor: Colors.white,
                child: Text(initialOf(workspace.name)),
              ),
            ),
            title: Text(workspace.name, style: Theme.of(context).textTheme.primaryValue?.strong),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (member != null)
                  Text(memberRoleLabel(l10n, member),
                      style: Theme.of(context).textTheme.metadata),
                if (workspace.isDevelopment) Text(l10n.environmentDev),
                // #974 — the home site, and a tap to change it,
                // once the workspace has more than one.
                if (sites) _HomeSiteLine(member: member),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [start, ?active],
            ),
            onTap: select,
          ),
        );
  }

  /// Whether the app opens [workspace] first, with the sign of a start page and no star, which would call it a favourite.
  /// One at a time: choosing another replaces it, and a tap on the chosen one lets the app open the last one used again.
  Widget _opensFirst(BuildContext context, WidgetRef ref, Workspace workspace, {required bool isDefault}) => IconButton(
    key: ValueKey('profile-default-${workspace.id}'),
    tooltip: isDefault ? context.l10n.profilesDefault : context.l10n.profilesMakeDefault,
    icon: Icon(
      isDefault ? Icons.home_rounded : Icons.home_outlined,
      color: isDefault ? Theme.of(context).colorScheme.primary : null,
    ),
    onPressed: () => ref.read(defaultWorkspaceIdProvider.notifier).toggle(workspace.id),
  );

  Widget _platformSection(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final inMe = Theme.of(context).extension<MeTokens>() != null;
    final tools = ExpansionTile(
    key: const ValueKey('profiles-platform-section'),
    shape: inMe ? null : const Border(), collapsedShape: inMe ? null : const Border(),
    leading: const RowSign(Icons.admin_panel_settings_outlined),
    title: Text(l10n.profilesAllWorkspaces),
    children: [const PlatformToolsEntries(),
  // #987 — a twin pair is ONE space with two sides, and the
  // list above has rendered it as one row since that issue.
  // This list used to emit a card per workspace row, so the
  // same space appeared twice, once "Development" and once
  // "Production", as though they were unrelated and belonged
  // to different people.
  for (final group in groupedOverviews(
    (ref.watch(allWorkspacesProvider).value ??
            const <WorkspaceOverview>[])
        .where((w) => !w.isMember)
        .toList(),
  ))
        ListTile(
          key: ValueKey('platform-workspace-${group.first.id}'),
          leading: const RowSign(Icons.lock_outline),
          title: Text(group.first.name),
          subtitle: Text(
            [?_environmentsLabel(l10n, group), l10n.profilesNotMember(group.first.memberCount)].join(' · '),
          ),
          // The sheet is about who to write to, and a pair has
          // one set of owners — the dev side is the one that
          // always exists (prod ⊆ dev, 0185).
          onTap: () =>
              showWorkspaceOwnersSheet(context, group.first),
        ),
    ],
  );
    return inMe ? tools : Card(child: tools);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspacesAsync = ref.watch(myWorkspacesProvider);
    final workspaces = workspacesAsync.value ?? const <Workspace>[];
    // #1650 — a list that could not be fetched is not an empty list: the
    // router sends a member here rather than to onboarding, and the
    // screen says so and offers the retry instead of "Add a profile".
    final failure = workspacesAsync.hasValue ? null : workspacesAsync.error;
    final unavailable = failure != null;
    final memberships = ref.watch(myMembershipsProvider).value ?? const [];
    final active = ref.watch(currentWorkspaceProvider).value;
    final defaultId = ref.watch(defaultWorkspaceIdProvider).value;
    final inMe = Theme.of(context).extension<MeTokens>() != null;

    return Scaffold(
      // #4795 slice 9 -- the page's bar, its worded "Add a profile" beside the entries
      appBar: pageBar(context, leading: PageBackButton.fallback(context),
        title: inMe ? l10n.mySpacesManage : l10n.profilesTitle,
        actions: [
          // Me has these doors in its own menu, and the ways to another place on the page this one was opened from
          if (!inMe) ...const [ApplicationRequestsEntry(), AccountPortalEntry()],
          // the portal's menu reaches the account's activity too: no second door beside it
          // #763 — one dot for the whole switcher, in the app bar.
          HelpDot(l10n.helpTopicSettings,
            anchor: HelpAnchor.profileProfiles,
          ),
          if (!unavailable && !inMe)
            pageBarAction(
              key: const ValueKey('profiles-add'),
              label: l10n.profilesAdd,
              onPressed: () => context.push(Routes.onboarding),
            ),
        ],
      ),
      // #4795 -- the person's workspaces a section, the platform owner's tools another, each name beside it at the desk.
      body: SectionedPage(
        id: 'profiles',
        header: [
          if (failure != null)
            ReadFailureBanner(
              key: const ValueKey('profiles-unavailable'),
              error: failure,
              // `refresh`, not `invalidate`: invalidate defers the rebuild
              // to the next frame, and with the router listening to this
              // keepAlive provider a deferred rebuild out of an error left
              // a notification unflushed at dispose (Riverpod 3.3.1 asserts
              // `_skippedNotification == null`); refresh rebuilds on the spot.
              onRetry: () => unawaited(ref.refresh(myWorkspacesProvider.future)),
            ),
          if (workspacesAsync.isLoading && !workspacesAsync.hasValue)
            const LinearProgressIndicator(),
        ],
        sections: [
          PageSection(
            id: 'mine',
            title: l10n.profilesSectionMine,
            card: false,
            children: [
              // #987 — a paired workspace renders once, as the couple, at
              // the dev's place; the prod row steps aside.
              for (final workspace in workspaces)
                if (_pairedTwin(workspaces, workspace) case final twin?)
                  if (workspace.isDevelopment)
                    WorkspacePairCard(
                      dev: workspace,
                      prod: twin,
                      activeId: active?.id,
                      roleLabel: memberships
                          .where((m) =>
                              m.workspaceId == (active?.id == twin.id ? twin.id : workspace.id))
                          .map((m) => memberRoleLabel(l10n, m))
                          .firstOrNull,
                      onSelect: (id) => ref
                          .read(activeWorkspaceIdProvider.notifier)
                          .select(id),
                    )
                  else
                    const SizedBox.shrink()
                else
                  _workspaceCard(context, ref, workspace, memberships, active?.id, defaultId),
            ],
          ),
          // #937 — the platform owner sees every other workspace in the
          // database, greyed out: not theirs to enter, but theirs to
          // know about. Tapping one names its owners.
          if (ref.watch(isPlatformOwnerProvider).value ?? false)
            PageSection(
              id: 'platform',
              title: l10n.profilesSectionPlatform,
              card: false,
              children: [_platformSection(context, ref)],
            ),
        ],
      ),
    );
  }
}

/// #974 — "Site: Pézenas" under the profile, tappable when there is a
/// choice. Nothing at all while the workspace has a single site: one
/// site is not a choice and not worth a line.
class _HomeSiteLine extends ConsumerWidget {
  const _HomeSiteLine({required this.member});

  final Member member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sites = ref.watch(sitesOfProvider(member.workspaceId)).value ??
        const <Site>[];
    if (sites.length < 2) return const SizedBox.shrink();
    final home = sites
            .where((s) => s.id == member.homeSiteId)
            .firstOrNull ??
        sites.where((s) => s.isDefault).firstOrNull ??
        sites.first;
    return ActionChip(
      key: ValueKey('profile-site-${member.workspaceId}'),
      avatar: const Icon(Icons.location_city_outlined, size: 16),
      label: Text(l10n.profilesSiteLine(home.name)),
      tooltip: l10n.profilesSitePick,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      onPressed: () => pickOwnHomeSite(context, ref, member),
    );
  }
}

/// Existing pairs always render together, regardless of the creation flag.
Workspace? _pairedTwin(List<Workspace> all, Workspace workspace) {
  if (workspace.pairId.isEmpty) return null;
  final twin = all
      .where((w) => w.pairId == workspace.pairId && w.id != workspace.id)
      .firstOrNull;
  if (twin == null) return null;
  return twin;
}

/// #987 — the twins of one space, side by side, as a single entry.
///
/// A pair is keyed by `pairId`; anything without one stands alone. The
/// server already orders by name then pair then environment, so a group
/// is a run of adjacent rows and the order inside it is dev first.
@visibleForTesting
List<List<WorkspaceOverview>> groupedOverviews(List<WorkspaceOverview> all) {
  final groups = <List<WorkspaceOverview>>[];
  final byPair = <String, List<WorkspaceOverview>>{};
  for (final w in all) {
    if (!w.isPaired) {
      groups.add([w]);
      continue;
    }
    final existing = byPair[w.pairId];
    if (existing == null) {
      final group = [w];
      byPair[w.pairId] = group;
      groups.add(group);
    } else {
      existing.add(w);
    }
  }
  // Dev first inside a pair, whatever order the rows arrived in: the
  // dev side is the one that always exists.
  for (final g in groups) {
    g.sort((a, b) => a.isDevelopment == b.isDevelopment
        ? 0
        : (a.isDevelopment ? -1 : 1));
  }
  return groups;
}

/// "Test" for a test business alone and "Test + Real" for a pair, whose two
/// sides stand on one card; null for a real one alone, which has no mark.
String? _environmentsLabel(
  AppLocalizations l10n,
  List<WorkspaceOverview> group,
) {
  if (group.length < 2) {
    return group.first.isDevelopment ? l10n.profilesPairDev : null;
  }
  return l10n.environmentsPair(l10n.profilesPairDev, l10n.profilesPairProd);
}

/// The words of a test business on its picture in the list of profiles, for a pointer and a screen reader; a real one
/// shows its picture alone.
class _TestHint extends StatelessWidget {
  const _TestHint({required this.isTest, required this.child});
  final bool isTest;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      isTest ? Tooltip(message: context.l10n.environmentDev, child: child) : child;
}
