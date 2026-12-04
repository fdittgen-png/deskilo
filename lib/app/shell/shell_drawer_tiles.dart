// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — the two widgets the drawer is made of: one destination and one
// collapsible group of them, which also draws a group's second levels. They
// were closures inside ShellDrawer.build.
import 'package:flutter/material.dart';

import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import 'shell_drawer_entries.dart';

/// One destination. #2313 — one line per entry: a label that wraps onto
/// three lines in a sidebar reads as fragments; it is cut with an ellipsis
/// instead and the tooltip-free full name stays in the semantics label.
class DrawerTile extends StatelessWidget {
  const DrawerTile({
    required this.entry,
    required this.path,
    required this.badge,
    this.trailing,
    super.key,
  });

  final DrawerEntry entry;
  final String path;

  /// The count that badges the entry; 0 for none.
  final int badge;

  /// An explicit loading or unavailable indicator in place of a count.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    return ListTile(
      key: ValueKey(e.key),
      leading: Icon(e.icon),
      title: Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      horizontalTitleGap: AppSpacing.md,
      minLeadingWidth: 24,
      selected: entryIsCurrent(e, path),
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
      selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
      trailing:
          trailing ??
          (badge > 0 ? Badge.count(count: badge, maxCount: 99) : null),
      onTap: e.onTap,
    );
  }
}

/// Where a group's title starts: after its icon. A second level's heading
/// starts there too.
const double _titleStart = AppSpacing.md + 24 + AppSpacing.lg;

/// A titled group of [entries], or a second level of one; nothing at all
/// when it has none.
class DrawerGroup extends StatelessWidget {
  const DrawerGroup({
    required this.id,
    required this.title,
    required this.icon,
    required this.entries,
    required this.tile,
    required this.expanded,
    this.after = const [],
    super.key,
  });

  /// Whether it is shown open before the person folds or unfolds it.
  final bool expanded;

  /// Widgets after the entries: the second levels of the group.
  final List<Widget> after;

  final String id;
  final String title;

  /// Null for a second level: a quieter heading in the column of its
  /// group's title, with no icon of its own.
  final IconData? icon;
  final List<DrawerEntry> entries;
  final Widget Function(DrawerEntry) tile;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty && after.isEmpty) return const SizedBox.shrink();
    final icon = this.icon;
    final theme = Theme.of(context);
    return ExpansionTile(
      key: PageStorageKey('drawer-group-$id-$expanded'),
      initiallyExpanded: expanded,
      dense: icon == null,
      tilePadding: icon == null
          ? const EdgeInsetsDirectional.only(
              start: _titleStart,
              end: AppSpacing.md,
            )
          : const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      leading: icon == null ? null : Icon(icon),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: icon == null
            ? theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )
            : null,
      ),
      shape: const Border(),
      collapsedShape: const Border(),
      children: [for (final e in entries) tile(e), ...after],
    );
  }
}
