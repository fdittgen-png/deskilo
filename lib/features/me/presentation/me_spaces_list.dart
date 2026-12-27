// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Home — my spaces, the way I arranged them: in groups that fold
// (Favorites and Other are always there, the rest are mine), searchable and
// sortable, and — in my own order — movable by holding a space for a second.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/demo/presentation/demo_environment.dart';
import '../../../core/i18n/country_names.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/server_label.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/presentation/business_kind_names.dart';
import '../../workspace/presentation/member_labels.dart';
import '../../workspace/presentation/screens/organisation_overview_screen.dart';
import '../../workspace/presentation/widgets/brand_swatch.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../workspace/providers/my_business_kind_providers.dart';
import '../../workspace/providers/organisation_providers.dart';
import '../application/me_spaces_layout.dart';
import '../providers/space_prefs_provider.dart';
import 'ending_acts.dart';
import 'me_other_houses.dart';
import 'me_space_card.dart';
import 'me_space_group_actions.dart';
import 'me_spaces_chrome.dart';
import 'me_workspace_row.dart';
import 'space_row_controls.dart';

class MeSpacesList extends ConsumerStatefulWidget {
  const MeSpacesList({
    super.key,
    required this.spaces,
    required this.memberships,
    required this.lastUsedId,
  });

  final List<Workspace> spaces;
  final List<Member> memberships;

  /// The space I entered last (kept for the quiet ring on its card).
  final String? lastUsedId;

  @override
  ConsumerState<MeSpacesList> createState() => _MeSpacesListState();
}

class _MeSpacesListState extends ConsumerState<MeSpacesList> {
  String _query = '';

  Member? _memberOf(Workspace s) =>
      widget.memberships.where((m) => m.workspaceId == s.id).firstOrNull;

  MeSpaceGroupActions get _groups => MeSpaceGroupActions(ref);

  String _groupName(AppLocalizations l10n, SpacePrefs prefs, String id) => MeSpaceGroupActions.nameOf(l10n, prefs, id);

  /// #2343 — the server these spaces live on: the one this process runs
  /// on (Settings may already hold the next one, pending a restart).
  String? _hostedOn(AppLocalizations l10n) {
    final booted = ref.watch(bootedBackendUrlProvider);
    final url = booted.isNotEmpty
        ? booted
        : ref.watch(activeBackendProvider).value?.url;
    return url == null ? null : serverLabel(l10n, url);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prefsStandIn = readsStandIn(ref, [spacePrefsProvider]);
    if (prefsStandIn != null) return prefsStandIn;
    final prefs = ref.watch(spacePrefsProvider).requireValue;
    final notifier = ref.read(spacePrefsProvider.notifier);
    final layout = MeSpacesLayout.of(
      prefs: prefs,
      spaces: widget.spaces,
      lastUsedId: widget.lastUsedId,
      query: _query,
      // #4006 — while the organisations are read, or when they cannot be,
      // every business stays where the person put it.
      organisations: ref.watch(myOrganisationsProvider).value ?? const [], // empty-ok: the layout
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeSpacesToolbar(
          sort: prefs.shownSort,
          onQuery: (v) => setState(() => _query = v),
          onSort: notifier.setSort,
          onAddGroup: () => _groups.add(context),
        ),
        if (layout.noMatch)
          Padding(
            key: const ValueKey('me-spaces-no-match'),
            padding: AppSpacing.lgAll,
            child: Text(
              l10n.meSpacesNoMatch,
              textAlign: TextAlign.center,
            ),
          ),
        for (final group in layout.groups)
          ..._group(context, prefs, layout, group),
      ],
    );
  }

  /// One group: its header, then its rows, why it is empty, or nothing
  /// while it is folded.
  List<Widget> _group(
    BuildContext context,
    SpacePrefs prefs,
    MeSpacesLayout layout,
    SpaceGroupRows group,
  ) {
    final l10n = context.l10n;
    final notifier = ref.read(spacePrefsProvider.notifier);
    final (:id, :keys, :organisation) = group;
    final folded = prefs.folded.contains(id);
    // #4006 — an organisation's houses keep the organisation's order.
    final canDrag = layout.canDrag && organisation == null;
    return [
      MeGroupHeader(
        id: id,
        title: organisation ?? _groupName(l10n, prefs, id),
        count: keys.length,
        folded: folded,
        own: prefs.groups.any((g) => g.id == id),
        onToggle: () => notifier.toggleFolded(id),
        onRename: () async {
          final name = await _groups.askName(
            context,
            initial: _groupName(l10n, prefs, id),
            exceptId: id,
          );
          if (name != null) await notifier.renameGroup(id, name);
        },
        onDelete: () => notifier.removeGroup(id),
        onOverview: switch (organisationOfGroup(id)) {
          final organisationId? => () =>
              OrganisationOverviewScreen.open(context, organisationId),
          null => null,
        },
      ),
      // #3281: an empty Favorites is only its header; the heart on a space
      // is the way in, no block of explanation is allocated to it.
      if (!folded &&
          keys.isEmpty &&
          id != SpaceGroup.favoritesGroup &&
          layout.explainsEmpty(id))
        Padding(
          key: ValueKey('me-group-empty-$id'),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            0,
            AppSpacing.xs,
            AppSpacing.md,
          ),
          child: Text(
            l10n.meGroupEmptyOwn,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        )
      else if (!folded && keys.isNotEmpty)
        ReorderableListView.builder(
          key: ValueKey('me-group-list-$id'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: keys.length,
          onReorderItem: (from, to) => notifier.reorder(keys, from, to, page: layout.page),
          proxyDecorator: (child, _, animation) => Material(
            color: MeTokens.none,
            elevation: 8,
            borderRadius: AppRadius.xxlAll,
            child: child,
          ),
          itemBuilder: (context, i) => _row(context, prefs, keys, keys[i],
              layout.rows[keys[i]]!,
              (index: canDrag ? i : null, housed: organisation != null, page: layout.page)),
        ),
      // #4008 — the organisation's houses the person may ask to join.
      if (!folded && organisation != null)
        if (organisationOfGroup(id) case final organisationId?)
          MeOtherHouses(organisationId: organisationId),
    ];
  }

  /// How the way out of one side is named: an owner hands over first, a
  /// lone space is left as a whole, and of a pair the test side says that it
  /// is one.
  String _leaveLabel(
    AppLocalizations l10n,
    Workspace side,
    Member? member,
    int sides,
  ) {
    if (member?.isOwner ?? false) return l10n.meLeaveOwner;
    if (sides == 1) return l10n.meLeaveAction;
    return side.isDevelopment
        ? l10n.meLeaveTestPlace(sides, side.name)
        : l10n.meLeavePlace(sides, side.name);
  }

  Widget _row(
    BuildContext context,
    SpacePrefs prefs,
    List<String> groupKeys,
    String key,
    List<Workspace> group,
    ({int? index, bool housed, List<String> page}) place,
  ) {
    final (index: dragIndex, :housed, :page) = place;
    final l10n = context.l10n;
    final notifier = ref.read(spacePrefsProvider.notifier);
    final members = [for (final space in group) (space, _memberOf(space))];
    // #4168 — the kind the business set, named; none when it chose none.
    final kind = ref.watch(myBusinessKindsProvider).value?[group.first.id];
    final demo = DemoEnvironment.maybeOf(context) != null;
    return MeWorkspaceRow(
      key: ValueKey('me-space-pair-${group.first.pairId.isEmpty ? group.first.id : group.first.pairId}'),
      dragIndex: dragIndex,
      controls: SpaceRowControls(
        rowKey: key,
        name: group.first.name,
        favorite: prefs.favorites.contains(key),
        rating: prefs.ratings[key],
        onFavorite: () => notifier.toggleFavorite(key),
        onRate: (stars) => notifier.rate(key, stars),
        // #4006 — a house stays in its organisation, in its order.
        onMoveToGroup: housed ? null : () => _groups.pick(context, key),
        // #4832 -- the Demo lives on no server the person should see
        hostedOn: demo ? null : _hostedOn(l10n),
        leave: [
          for (final (space, member) in members)
            SpaceLeaveItem(
              id: space.id,
              label: _leaveLabel(l10n, space, member, group.length),
              enabled: !(member?.isOwner ?? false),
              onLeave: () => EndingActs(ref).leave(context,
                id: space.id,
                name: space.name,
                isOwner: member?.isOwner ?? false,
              ),
            ),
        ],
        onUp: housed || prefs.moved(groupKeys, key, -1) == null
            ? null
            : () => notifier.move(groupKeys, key, -1, page: page),
        onDown: housed || prefs.moved(groupKeys, key, 1) == null
            ? null
            : () => notifier.move(groupKeys, key, 1, page: page),
      ),
      // Only a business with a test side says so; for a real one alone the
      // line stays empty, so that every row keeps the same height. A Demo
      // business says Demo.
      environmentHint: demo
          ? l10n.demoSessionBadge
          : group.any((s) => s.isDevelopment)
          ? l10n.meTestBusinessHint
          : '',
      avatar: WorkspaceAvatar(workspace: group.first),
      // #2313 — production's identity when the pair has one.
      brand: spaceBrand(group.first),
      name: group.first.name,
      lastUsed: group.any((s) => s.id == widget.lastUsedId),
      detail: {
        if (kind != null) businessKindLabel(l10n, kind) ?? kind,
        // #4006 — where the business is and what it counts in.
        if (group.first.countryCode.isNotEmpty)
          localizedCountryName(l10n, group.first.countryCode),
        if (group.first.currencyCode.isNotEmpty) group.first.currencyCode,
        for (final (_, member) in members)
          if (member != null)
            if (member.status == MemberStatus.pending) l10n.meSpacePending else memberRoleLabel(l10n, member),
      }.join(' · '),
      actions: [
        // #4131 — side by side while every word fits, else one under the other.
        Expanded(
          child: MeSpaceActions(sides: members, lastUsedId: widget.lastUsedId),
        ),
      ],
    );
  }
}
