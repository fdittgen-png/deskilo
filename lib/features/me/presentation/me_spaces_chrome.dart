// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Home — the controls around my list of spaces: the search, sort and
// new-group line above it, and each group's header.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/motion/motion.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/search_field.dart';
import '../../../core/ui/me_kit/me_menu.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';

/// Search, sort and a new group, on one line.
class MeSpacesToolbar extends StatelessWidget {
  const MeSpacesToolbar({
    super.key,
    required this.sort,
    required this.onQuery,
    required this.onSort,
    required this.onAddGroup,
  });
  final SpaceSort sort;
  final ValueChanged<String> onQuery;
  final ValueChanged<SpaceSort> onSort;
  final VoidCallback onAddGroup;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: AppSearchField(
              fieldKey: const ValueKey('me-spaces-search'),
              clearKey: const ValueKey('me-spaces-search-clear'),
              hint: l10n.meSpacesSearch,
              dense: true,
              pill: true,
              onChanged: onQuery,
            ),
          ),
          MeSpacesSortMenu(sort: sort, onSort: onSort),
          IconButton(
            key: const ValueKey('me-spaces-add-group'),
            tooltip: l10n.meGroupAdd,
            style: IconButton.styleFrom(side: BorderSide.none),
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: onAddGroup,
          ),
        ],
      ),
    );
  }
}

/// The sort of the person's places: by hand, recent, rating, A to Z. Kept on this device.
class MeSpacesSortMenu extends StatelessWidget {
  const MeSpacesSortMenu({super.key, required this.sort, required this.onSort, this.named = false});

  final SpaceSort sort;
  final ValueChanged<SpaceSort> onSort;

  /// Whether the sort that holds is said on the button, where its line has room for the words.
  final bool named;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String label(SpaceSort s) => switch (s) {
      SpaceSort.byHand => l10n.meSortHand,
      SpaceSort.recent => l10n.meSortRecent,
      SpaceSort.rating => l10n.meSortRating,
      SpaceSort.alphabet => l10n.meSortAlphabet,
    };
    return MeMenuButton<SpaceSort>(
      key: const ValueKey('me-spaces-sort'),
      tooltip: l10n.meSortTooltip,
      icon: Icons.sort,
      onSelected: onSort,
      entries: [
        for (final s in SpaceSort.values)
          MeMenuEntry(
            key: ValueKey('me-spaces-sort-${s.wire}'),
            value: s,
            checked: s == sort,
            child: Text(label(s)),
          ),
      ],
      child: named ? _Named(icon: Icons.sort, words: label(sort)) : null,
    );
  }
}

/// A quiet button that says what holds: its sign, its words, and that there is more behind it.
class _Named extends StatelessWidget {
  const _Named({required this.icon, required this.words});

  final IconData icon;
  final String words;

  @override
  Widget build(BuildContext context) {
    final color = MeTokens.of(context).secondaryText;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: MeLayout.minTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MeSpace.s3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: MeSpace.s1,
          children: [
            Icon(icon, size: MeSpace.s5, color: color),
            Text(words, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color)),
            Icon(Icons.expand_more_rounded, size: MeSpace.s5, color: color),
          ],
        ),
      ),
    );
  }
}

/// A group's heading: a tap puts its places away or brings them back; it says how many they are, and my own group can be
/// renamed or removed.
class MeGroupHeader extends StatelessWidget {
  const MeGroupHeader({
    super.key,
    required this.id,
    required this.title,
    required this.count,
    required this.folded,
    required this.own,
    required this.onToggle,
    required this.onRename,
    required this.onDelete,
    this.onOverview,
  });
  final String id, title;
  final int count;
  final bool folded, own;
  final VoidCallback onToggle, onRename, onDelete;

  /// #4007 — an organisation's group opens its houses side by side.
  final VoidCallback? onOverview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, t = MeTokens.of(context);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            expanded: !folded,
            child: InkWell(
              key: ValueKey('me-group-$id'),
              borderRadius: MeRadius.entryAll,
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: MeLayout.minTarget),
                child: MeHeading(
                  title,
                  words: Row(
                    spacing: MeSpace.s2,
                    children: [
                      if (id == SpaceGroup.favoritesGroup)
                        Icon(Icons.favorite_rounded, size: MeSpace.s4, color: t.states.danger),
                      Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Text(
                        '$count',
                        key: ValueKey('me-group-count-$id'),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: t.secondaryText),
                      ),
                    ],
                  ),
                  end: count == 0
                      ? null
                      : AnimatedRotation(
                          turns: folded ? 0 : 0.5,
                          duration: MotionTokens.quick,
                          child: Icon(Icons.expand_more_rounded, size: MeSpace.s5, color: t.secondaryText),
                        ),
                ),
              ),
            ),
          ),
        ),
        if (onOverview case final open?)
          TextButton(
            key: ValueKey('me-group-overview-$id'),
            onPressed: open,
            child: Text(l10n.organisationOverviewTitle),
          ),
        if (own)
          MeMenuButton<_GroupAction>(
            key: ValueKey('me-group-menu-$id'),
            tooltip: l10n.spaceOptions(title),
            icon: Icons.more_horiz_rounded,
            onSelected: (v) => switch (v) {
              _GroupAction.rename => onRename(),
              _GroupAction.delete => onDelete(),
            },
            entries: [
              MeMenuEntry(
                key: ValueKey('me-group-rename-$id'),
                value: _GroupAction.rename,
                child: Text(l10n.meGroupRename),
              ),
              MeMenuEntry(
                key: ValueKey('me-group-delete-$id'),
                value: _GroupAction.delete,
                child: Text(l10n.meGroupDelete),
              ),
            ],
          ),
      ],
    );
  }
}

enum _GroupAction { rename, delete }
